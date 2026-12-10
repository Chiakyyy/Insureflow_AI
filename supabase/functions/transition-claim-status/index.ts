import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";

// Defines allowed state-machine transitions for claim processing.
const ALLOWED_TRANSITIONS: Record<string, string[]> = {
  declare: ["en_verification"],
  en_verification: [
    "pieces_complementaires",
    "expertise",
    "decision_en_cours",
  ],
  pieces_complementaires: ["en_verification"],
  expertise: ["decision_en_cours"],
  decision_en_cours: ["accepte_simulation", "refuse_simulation"],
  accepte_simulation: ["cloture"],
  refuse_simulation: ["cloture"],
};

// Enforces role-based state transitions with optimistic concurrency control.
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

    const { data: profile } = await adminClient
      .from("profiles")
      .select("role")
      .eq("id", user.id)
      .maybeSingle();

    const role = profile?.role;
    if (role !== "gestionnaire" && role !== "admin") {
      return jsonResponse({ error: "Accès réservé aux gestionnaires." }, 403);
    }

    const body = await req.json();
    const claimId = String(body.claim_id ?? "").trim();
    const expectedStatus = String(body.expected_status ?? "").trim();
    const targetStatus = String(body.target_status ?? "").trim();
    const reason = String(body.reason ?? "").trim();

    if (!claimId || !expectedStatus || !targetStatus) {
      return jsonResponse({ error: "Paramètres de transition invalides." }, 422);
    }

    const allowedTargets = ALLOWED_TRANSITIONS[expectedStatus] ?? [];
    if (!allowedTargets.includes(targetStatus)) {
      return jsonResponse({ error: "Transition de statut non autorisée." }, 422);
    }

    if (
      (targetStatus === "accepte_simulation" ||
        targetStatus === "refuse_simulation") &&
      !reason
    ) {
      return jsonResponse(
        { error: "Un motif est obligatoire pour enregistrer une décision." },
        422,
      );
    }

    const { data: claim } = await adminClient
      .from("claims")
      .select("id, assigned_handler_id, status, version")
      .eq("id", claimId)
      .maybeSingle();

    if (!claim) {
      return jsonResponse({ error: "Dossier introuvable." }, 404);
    }

    if (role === "gestionnaire" && claim.assigned_handler_id !== user.id) {
      return jsonResponse({ error: "Dossier non assigné à ce gestionnaire." }, 403);
    }

    const { data: updated, error: updateError } = await adminClient
      .from("claims")
      .update({
        status: targetStatus,
        decision_reason: reason || null,
        version: claim.version + 1,
      })
      .eq("id", claimId)
      .eq("status", expectedStatus)
      .select("id, status, version")
      .maybeSingle();

    if (updateError) {
      return jsonResponse({ error: "Erreur lors de la mise à jour." }, 500);
    }

    if (!updated) {
      return jsonResponse(
        {
          error:
            "Conflit de mise à jour : le statut du dossier a déjà été modifié.",
        },
        409,
      );
    }

    await adminClient.from("claim_status_history").insert({
      claim_id: claimId,
      actor_id: user.id,
      actor_role: role,
      from_status: expectedStatus,
      to_status: targetStatus,
      reason: reason || null,
    });

    console.log(
      JSON.stringify({
        request_id: requestId,
        claim_id: claimId,
        status: targetStatus,
        duration_ms: Date.now() - startedAt,
      }),
    );

    return jsonResponse(updated, 200);
  } catch (_) {
    return jsonResponse({ error: "Erreur serveur lors de la transition." }, 500);
  }
});
