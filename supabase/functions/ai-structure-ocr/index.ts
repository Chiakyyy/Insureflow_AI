import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";
import { redactSensitiveText } from "../_shared/redaction.ts";
import { finalizeAiQuota, reserveAiQuota } from "../_shared/aiQuota.ts";
import { CloudflareWorkersAIProvider } from "../_shared/aiProvider.ts";

// Structures redacted latin ocr text into validated json fields.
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

    const rawText = String(body.raw_text ?? "");
    const documentType = body.document_type;
    const idempotencyKey = String(body.idempotency_key ?? "").trim();

    if (
      !rawText.trim() ||
      (documentType !== "carte_grise" && documentType !== "attestation") ||
      !idempotencyKey
    ) {
      return jsonResponse({ error: "Paramètres OCR invalides." }, 400);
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
      feature: "ocr_structure",
      idempotencyKey,
      requestId,
    });

    if (!quota.ok) {
      return jsonResponse({ error: quota.error }, quota.status);
    }

    const { redactedText, redactionCount } = redactSensitiveText(rawText);

    try {
      const structured = await provider.structureOcr(redactedText, documentType);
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
          feature: "ocr_structure",
          user_prefix: user.id.slice(0, 8),
          status: "completed",
          duration_ms: durationMs,
          redaction_count: redactionCount,
        }),
      );

      return jsonResponse({
        ...(structured as Record<string, unknown>),
        redaction_count: redactionCount,
      });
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
