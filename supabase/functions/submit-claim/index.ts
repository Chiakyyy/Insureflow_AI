import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import { createSupabaseClients } from "../_shared/supabaseClients.ts";

// Handles idempotent claim submission, validation, and attachment linking.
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

    // Looks up the caller role and auto-provisions a missing policyholder row.
    const initialLookup = await adminClient
      .from("profiles")
      .select("id, role")
      .eq("id", user.id)
      .maybeSingle();

    let profile = initialLookup.data;
    const profileError = initialLookup.error;

    if (profileError) {
      console.error(
        JSON.stringify({
          request_id: requestId,
          profile_error_code: profileError.code,
          profile_error_message: profileError.message,
        }),
      );
    }

    if (!profileError && !profile) {
      await adminClient
        .from("profiles")
        .upsert(
          { id: user.id, role: "assure" },
          { onConflict: "id", ignoreDuplicates: true },
        );
      const refetched = await adminClient
        .from("profiles")
        .select("id, role")
        .eq("id", user.id)
        .maybeSingle();
      profile = refetched.data;
    }

    const role = (profile?.role ?? "").trim().toLowerCase();
    if (role !== "assure") {
      console.warn(
        JSON.stringify({
          request_id: requestId,
          code: "ROLE_NOT_ASSURE",
          detected_role: role || "missing",
          profile_error_code: profileError?.code ?? null,
        }),
      );
      return jsonResponse(
        {
          error:
            `Accès refusé : compte de type "${role || "inconnu"}". ` +
            "Seul un compte assuré peut déclarer un sinistre.",
          code: "ROLE_NOT_ASSURE",
          detected_role: role || "missing",
          profile_error_code: profileError?.code ?? null,
        },
        403,
      );
    }

    const body = await req.json();
    const idempotencyKey = String(body.idempotency_key ?? "").trim();
    const policyId = String(body.policy_id ?? "").trim();
    const vehicleId = String(body.vehicle_id ?? "").trim();
    const claimType = String(body.claim_type ?? "").trim();
    const incidentAtRaw = String(body.incident_at ?? "").trim();
    const locationLabel = String(body.location_label ?? "").trim();
    const driverType = String(body.driver_type ?? "").trim();
    const initialNarrative = String(body.initial_narrative ?? "").trim();
    const attachments = Array.isArray(body.attachments) ? body.attachments : [];

    if (
      !idempotencyKey ||
      !policyId ||
      !vehicleId ||
      !["materiel", "bris_de_glace"].includes(claimType) ||
      !incidentAtRaw ||
      !locationLabel ||
      !["assure", "autre"].includes(driverType) ||
      !initialNarrative ||
      attachments.length > 5
    ) {
      return jsonResponse({ error: "Données de déclaration invalides." }, 422);
    }

    const { data: existingClaim } = await adminClient
      .from("claims")
      .select("id, reference, status, submitted_at")
      .eq("owner_id", user.id)
      .eq("idempotency_key", idempotencyKey)
      .maybeSingle();

    if (existingClaim) {
      console.log(
        JSON.stringify({
          request_id: requestId,
          claim_id: existingClaim.id,
          status: existingClaim.status,
          duration_ms: Date.now() - startedAt,
        }),
      );
      return jsonResponse(existingClaim, 200);
    }

    // Allows a five-minute clock-skew window while rejecting future dates.
    const incidentMs = Date.parse(incidentAtRaw);
    if (
      Number.isNaN(incidentMs) ||
      incidentMs > Date.now() + 5 * 60 * 1000
    ) {
      return jsonResponse(
        { error: "La date du sinistre ne peut pas être dans le futur." },
        422,
      );
    }
    const incidentAt = new Date(incidentMs);

    const { data: policy } = await adminClient
      .from("policies")
      .select("id, owner_id, vehicle_id, start_date, end_date")
      .eq("id", policyId)
      .eq("owner_id", user.id)
      .maybeSingle();

    if (!policy || policy.vehicle_id !== vehicleId) {
      console.warn(
        JSON.stringify({ request_id: requestId, code: "OWNERSHIP_MISMATCH" }),
      );
      return jsonResponse(
        {
          error:
            "Accès refusé : ce contrat ou ce véhicule n'appartient pas à votre compte.",
          code: "OWNERSHIP_MISMATCH",
        },
        403,
      );
    }

    const incidentDay = incidentAt.toISOString().split("T")[0];
    const isOutOfPolicyDates =
      incidentDay < policy.start_date || incidentDay > policy.end_date;

    const year = new Date().getUTCFullYear();
    const randomCode = Math.floor(100000 + Math.random() * 900000);
    const reference = `SIN-${year}-${randomCode}`;

    const { data: insertedClaim, error: insertError } = await adminClient
      .from("claims")
      .insert({
        reference,
        owner_id: user.id,
        vehicle_id: vehicleId,
        policy_id: policyId,
        idempotency_key: idempotencyKey,
        claim_type: claimType,
        status: "declare",
        incident_at: incidentAt.toISOString(),
        location_label: locationLabel,
        latitude: body.latitude ?? null,
        longitude: body.longitude ?? null,
        driver_type: driverType,
        driver_name: body.driver_name ?? null,
        vehicle_drivable: body.vehicle_drivable ?? true,
        initial_narrative: initialNarrative,
        third_party_identified: body.third_party_identified ?? false,
        third_party_info: body.third_party_info ?? null,
        witnesses_info: body.witnesses_info ?? null,
        report_type: body.report_type ?? "aucun",
        is_out_of_policy_dates: isOutOfPolicyDates,
        missing_documents: Array.isArray(body.missing_documents)
          ? body.missing_documents
          : [],
      })
      .select("id, reference, status, submitted_at")
      .single();

    if (insertError || !insertedClaim) {
      return jsonResponse(
        { error: "Impossible d’enregistrer le sinistre." },
        500,
      );
    }

    for (const item of attachments) {
      const filePath = String(item.file_path ?? "");
      if (!filePath.startsWith(`${user.id}/`)) {
        console.warn(
          JSON.stringify({
            request_id: requestId,
            code: "INVALID_ATTACHMENT_PATH",
          }),
        );
        return jsonResponse(
          {
            error: "Accès refusé : chemin de pièce jointe invalide.",
            code: "INVALID_ATTACHMENT_PATH",
          },
          403,
        );
      }

      await adminClient.from("claim_attachments").insert({
        claim_id: insertedClaim.id,
        owner_id: user.id,
        uploaded_by: user.id,
        attachment_type: item.attachment_type,
        file_path: filePath,
        file_name: item.file_name,
        mime_type: item.mime_type,
        file_size_bytes: item.file_size_bytes,
        is_complement: false,
      });
    }

    await adminClient.from("claim_status_history").insert({
      claim_id: insertedClaim.id,
      actor_id: user.id,
      actor_role: "assure",
      from_status: null,
      to_status: "declare",
      reason: "Déclaration initiale transmise.",
    });

    console.log(
      JSON.stringify({
        request_id: requestId,
        claim_id: insertedClaim.id,
        status: insertedClaim.status,
        duration_ms: Date.now() - startedAt,
      }),
    );

    return jsonResponse(insertedClaim, 200);
  } catch (_) {
    return jsonResponse({ error: "Erreur serveur lors de la déclaration." }, 500);
  }
});
