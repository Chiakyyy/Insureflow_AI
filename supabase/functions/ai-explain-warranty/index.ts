import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";
import { redactSensitiveText } from "../_shared/redaction.ts";
import { finalizeAiQuota, reserveAiQuota } from "../_shared/aiQuota.ts";
import {
  AiProviderError,
  CloudflareWorkersAIProvider,
} from "../_shared/aiProvider.ts";

// Explains declared policy coverages in plain french without confirming coverage.
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const requestId = crypto.randomUUID();
  const startedAt = Date.now();

  try {
    const { userClient, adminClient } = createSupabaseClients(
      req.headers.get("Authorization"),
    );

    const {
      data: { user },
      error: authError,
    } = await userClient.auth.getUser();

    if (authError || !user) {
      return jsonResponse({ error: "Authentification requise." }, 401);
    }

    const body = await req.json();
    if (body.consent_accepted !== true) {
      return jsonResponse({ error: "Consentement explicite requis." }, 400);
    }

    const policyId = body.policy_id ? String(body.policy_id) : null;
    const coverages = Array.isArray(body.coverages)
      ? body.coverages.map((c: unknown) => String(c).trim()).filter(Boolean)
      : [];
    const deductibleAmount =
      typeof body.deductible_amount === "number" ? body.deductible_amount : null;
    const question = body.question ? String(body.question) : "";
    const idempotencyKey = String(body.idempotency_key ?? "").trim();

    if ((coverages.length === 0 && deductibleAmount === null) || !idempotencyKey) {
      return jsonResponse({ error: "Garanties manquantes." }, 400);
    }

    if (policyId) {
      const { data: policy } = await userClient
        .from("policies")
        .select("id")
        .eq("id", policyId)
        .maybeSingle();

      if (!policy) {
        return jsonResponse({ error: "Contrat introuvable." }, 404);
      }
    }

    const provider = CloudflareWorkersAIProvider.fromEnv();
    if (!provider) {
      return jsonResponse(
        { error: "Le service IA est temporairement indisponible." },
        503,
      );
    }

    const quota = await reserveAiQuota({
      adminClient,
      userId: user.id,
      feature: "warranty_explanation",
      idempotencyKey,
      requestId,
    });

    if (!quota.ok) {
      return jsonResponse({ error: quota.error }, quota.status);
    }

    const { redactedText, redactionCount } = question
      ? redactSensitiveText(question, 1000)
      : { redactedText: "", redactionCount: 0 };

    try {
      const result = await provider.explainWarranty({
        coverages,
        deductibleAmount,
        redactedQuestion: redactedText || undefined,
      });
      const durationMs = Date.now() - startedAt;
      await finalizeAiQuota({
        adminClient,
        logId: quota.logId,
        status: "completed",
        durationMs,
      });

      console.log(
        JSON.stringify({
          request_id: requestId,
          feature: "warranty_explanation",
          user_prefix: user.id.slice(0, 8),
          status: "completed",
          duration_ms: durationMs,
          redaction_count: redactionCount,
        }),
      );

      return jsonResponse(result);
    } catch (error) {
      const durationMs = Date.now() - startedAt;
      const errorCode =
        error instanceof AiProviderError ? error.code : "CLOUDFLARE_HTTP_ERROR";
      const upstreamStatus =
        error instanceof AiProviderError ? error.upstreamStatus ?? null : null;

      console.error(
        JSON.stringify({
          request_id: requestId,
          feature: "warranty_explanation",
          error_code: errorCode,
          upstream_status: upstreamStatus,
          duration_ms: durationMs,
        }),
      );

      await finalizeAiQuota({
        adminClient,
        logId: quota.logId,
        status: "failed",
        durationMs,
      });

      const httpStatus = errorCode === "AI_TIMEOUT" ? 504 : 503;
      return jsonResponse(
        {
          error: "Le service IA est temporairement indisponible.",
          code: errorCode,
        },
        httpStatus,
      );
    }
  } catch (_) {
    return jsonResponse({ error: "Erreur serveur IA." }, 500);
  }
});
