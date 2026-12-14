import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

export const USER_DAILY_AI_LIMIT = 3;
export const GLOBAL_DAILY_AI_LIMIT = 20;

// Reserves an idempotent ai quota slot and cleans up stale pending rows.
export async function reserveAiQuota(params: {
  adminClient: SupabaseClient;
  userId: string;
  feature: "ocr_structure" | "narrative_reformulation" | "warranty_explanation";
  idempotencyKey: string;
  requestId: string;
}): Promise<{ ok: true; logId: string } | { ok: false; status: number; error: string }> {
  const { adminClient, userId, feature, idempotencyKey, requestId } = params;
  const isQuotaEnabled = Deno.env.get("ENABLE_AI_QUOTA") !== "false";
  const today = new Date().toISOString().split("T")[0];

  const staleCutoff = new Date(Date.now() - 60_000).toISOString();
  await adminClient
    .from("ai_usage_logs")
    .update({ status: "failed" })
    .eq("status", "pending")
    .lt("created_at", staleCutoff);

  if (isQuotaEnabled) {
    const { count: userCount } = await adminClient
      .from("ai_usage_logs")
      .select("id", { count: "exact", head: true })
      .eq("user_id", userId)
      .eq("usage_date", today)
      .in("status", ["pending", "completed"]);

    if ((userCount ?? 0) >= USER_DAILY_AI_LIMIT) {
      return {
        ok: false,
        status: 429,
        error:
          "Quota personnel atteint (3 requêtes IA par jour). Vous pouvez continuer manuellement.",
      };
    }

    const { count: globalCount } = await adminClient
      .from("ai_usage_logs")
      .select("id", { count: "exact", head: true })
      .eq("usage_date", today)
      .in("status", ["pending", "completed"]);

    if ((globalCount ?? 0) >= GLOBAL_DAILY_AI_LIMIT) {
      return {
        ok: false,
        status: 429,
        error:
          "Quota quotidien global du service IA atteint. Vous pouvez continuer manuellement.",
      };
    }
  }

  const { data: inserted, error: insertError } = await adminClient
    .from("ai_usage_logs")
    .insert({
      user_id: userId,
      feature,
      idempotency_key: idempotencyKey,
      usage_date: today,
      status: "pending",
      request_id: requestId,
    })
    .select("id")
    .single();

  if (insertError) {
    if (insertError.code === "23505") {
      return {
        ok: false,
        status: 409,
        error: "Une requête identique est déjà en cours.",
      };
    }
    return {
      ok: false,
      status: 500,
      error: "Impossible de réserver le quota IA.",
    };
  }

  return { ok: true, logId: inserted.id as string };
}

// Marks an ai usage log row as completed or failed with duration.
export async function finalizeAiQuota(params: {
  adminClient: SupabaseClient;
  logId: string;
  status: "completed" | "failed";
  durationMs: number;
}): Promise<void> {
  await params.adminClient
    .from("ai_usage_logs")
    .update({
      status: params.status,
      duration_ms: params.durationMs,
    })
    .eq("id", params.logId);
}
