import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";

// Allows administrators to assign or unassign a claim to a staff handler.
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const requestId = crypto.randomUUID();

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

    const { data: callerProfile } = await adminClient
      .from("profiles")
      .select("role")
      .eq("id", user.id)
      .maybeSingle();

    if (callerProfile?.role !== "admin") {
      return jsonResponse(
        { error: "Accès réservé aux administrateurs." },
        403,
      );
    }

    const body = await req.json();
    const claimId = String(body.claim_id ?? "").trim();
    const handlerId = body.handler_id ? String(body.handler_id).trim() : null;

    if (!claimId) {
      return jsonResponse({ error: "Identifiant de dossier manquant." }, 400);
    }

    const { data: claim } = await adminClient
      .from("claims")
      .select("id, version")
      .eq("id", claimId)
      .maybeSingle();

    if (!claim) {
      return jsonResponse({ error: "Dossier introuvable." }, 404);
    }

    if (handlerId) {
      const { data: handlerProfile } = await adminClient
        .from("profiles")
        .select("role")
        .eq("id", handlerId)
        .maybeSingle();

      if (
        !handlerProfile ||
        (handlerProfile.role !== "gestionnaire" &&
          handlerProfile.role !== "admin")
      ) {
        return jsonResponse(
          { error: "Le compte sélectionné n’est pas un gestionnaire valide." },
          422,
        );
      }
    }

    const { data: updated, error: updateError } = await adminClient
      .from("claims")
      .update({
        assigned_handler_id: handlerId,
        version: claim.version + 1,
      })
      .eq("id", claimId)
      .select("id, assigned_handler_id, version")
      .single();

    if (updateError || !updated) {
      return jsonResponse({ error: "Impossible d’assigner le dossier." }, 500);
    }

    console.log(
      JSON.stringify({
        request_id: requestId,
        claim_id: claimId,
        actor_id: user.id.slice(0, 8),
        status: "assigned",
      }),
    );

    return jsonResponse(updated, 200);
  } catch (_) {
    return jsonResponse({ error: "Erreur serveur lors de l’assignation." }, 500);
  }
});
