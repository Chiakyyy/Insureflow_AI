import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";

// Handles timestamped complementary uploads and document request resolution.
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
    const claimId = String(body.claim_id ?? "").trim();
    const documentRequestId = body.document_request_id
      ? String(body.document_request_id)
      : null;
    const attachment = body.attachment;

    if (!claimId || !attachment) {
      return jsonResponse({ error: "Pièce complémentaire invalide." }, 422);
    }

    const { data: claim } = await adminClient
      .from("claims")
      .select("id, owner_id, status, version")
      .eq("id", claimId)
      .maybeSingle();

    if (!claim || claim.owner_id !== user.id) {
      return jsonResponse({ error: "Accès refusé à ce dossier." }, 403);
    }

    if (claim.status === "cloture") {
      return jsonResponse(
        { error: "Ce dossier est clôturé et n’accepte plus de pièces." },
        422,
      );
    }

    const filePath = String(attachment.file_path ?? "");
    if (!filePath.startsWith(`${user.id}/`)) {
      return jsonResponse({ error: "Chemin de fichier non autorisé." }, 403);
    }

    const { data: insertedAttachment, error: attachError } = await adminClient
      .from("claim_attachments")
      .insert({
        claim_id: claimId,
        owner_id: user.id,
        uploaded_by: user.id,
        document_request_id: documentRequestId,
        attachment_type: attachment.attachment_type ?? "complement",
        file_path: filePath,
        file_name: attachment.file_name,
        mime_type: attachment.mime_type,
        file_size_bytes: attachment.file_size_bytes,
        is_complement: true,
      })
      .select("id")
      .single();

    if (attachError || !insertedAttachment) {
      return jsonResponse(
        { error: "Impossible d’enregistrer la pièce complémentaire." },
        500,
      );
    }

    if (documentRequestId) {
      await adminClient
        .from("claim_document_requests")
        .update({
          status: "traite",
          fulfilled_attachment_id: insertedAttachment.id,
          resolved_at: new Date().toISOString(),
        })
        .eq("id", documentRequestId)
        .eq("claim_id", claimId);

      const { count: remaining } = await adminClient
        .from("claim_document_requests")
        .select("id", { count: "exact", head: true })
        .eq("claim_id", claimId)
        .eq("status", "non_traite");

      if ((remaining ?? 0) === 0 && claim.status === "pieces_complementaires") {
        await adminClient
          .from("claims")
          .update({
            status: "en_verification",
            version: claim.version + 1,
          })
          .eq("id", claimId)
          .eq("status", "pieces_complementaires");

        await adminClient.from("claim_status_history").insert({
          claim_id: claimId,
          actor_id: user.id,
          actor_role: "assure",
          from_status: "pieces_complementaires",
          to_status: "en_verification",
          reason: "Pièces complémentaires transmises par l’assuré.",
        });
      }
    }

    console.log(
      JSON.stringify({
        request_id: requestId,
        claim_id: claimId,
        status: claim.status,
        duration_ms: Date.now() - startedAt,
      }),
    );

    return jsonResponse({ attachment_id: insertedAttachment.id }, 200);
  } catch (_) {
    return jsonResponse(
      { error: "Erreur serveur lors de l’ajout de la pièce." },
      500,
    );
  }
});
