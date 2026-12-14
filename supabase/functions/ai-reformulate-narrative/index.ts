import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";
import { redactSensitiveText } from "../_shared/redaction.ts";
import { finalizeAiQuota, reserveAiQuota } from "../_shared/aiQuota.ts";
import { CloudflareWorkersAIProvider } from "../_shared/aiProvider.ts";

// Reformulates a redacted claim narrative into neutral chronological french.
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

    const narrative = String(body.narrative ?? "").trim();
    const claimType = body.claim_type;
    const idempotencyKey = String(body.idempotency_key ?? "").trim();

    if (
      narrative.length < 15 ||
      (claimType !== "materiel" && claimType !== "bris_de_glace") ||
      !idempotencyKey
    ) {
      return jsonResponse(
        { error: "Récit trop court (minimum 15 caractères) ou invalide." },
        400,
      );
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
      feature: "narrative_reformulation",
      idempotencyKey,
      requestId,
    });

    if (!quota.ok) {
      return jsonResponse({ error: quota.error }, quota.status);
    }

    const { redactedText, redactionCount } = redactSensitiveText(narrative);

    try {
      const result = await provider.reformulateNarrative(
        redactedText,
        claimType,
      );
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
          feature: "narrative_reformulation",
          user_prefix: user.id.slice(0, 8),
          status: "completed",
          duration_ms: durationMs,
          redaction_count: redactionCount,
        }),
      );

      return jsonResponse(result);
    } catch (_) {
      await finalizeAiQuota({
        adminClient,
        logId: quota.logId,
        status: "failed",
        durationMs: Date.now() - startedAt,
      });
      return jsonResponse(
        { error: "Le service IA est temporairement indisponible." },
        503,
      );
    }
  } catch (_) {
    return jsonResponse({ error: "Erreur serveur IA." }, 500);
  }
});
