import { z } from "npm:zod@3.24.2";
import {
  buildGuardrailedSystemPrompt,
  wrapUntrustedBlock,
} from "./promptGuard.ts";

export const CarteGriseAiSchema = z.object({
  immatriculation: z.string().nullable(),
  marque: z.string().nullable(),
  modele: z.string().nullable(),
  annee: z.number().int().nullable(),
  vin: z.string().nullable(),
  missing_fields: z.array(z.string()),
  disclaimer: z.string(),
});

export const AttestationAiSchema = z.object({
  compagnie: z.string().nullable(),
  numero_police: z.string().nullable(),
  date_debut: z.string().nullable(),
  date_fin: z.string().nullable(),
  immatriculation: z.string().nullable(),
  missing_fields: z.array(z.string()),
  disclaimer: z.string(),
});

export const NarrativeAiSchema = z.object({
  reformulated_narrative: z.string(),
  key_facts: z.array(z.string()),
  warnings: z.array(z.string()),
  disclaimer: z.string(),
});

export const WarrantyAiSchema = z.object({
  summary: z.string(),
  clauses: z.array(
    z.object({
      title: z.string(),
      plain_explanation: z.string(),
      common_exclusions_note: z
        .string()
        .default(
          "Sous réserve des exclusions prévues aux conditions générales du contrat.",
        ),
    }),
  ),
  disclaimer: z
    .string()
    .default(
      "Explication pédagogique indicative — ne confirme aucune prise en charge réelle.",
    ),
});

// Represents a typed ai provider error with safe diagnostic code.
export class AiProviderError extends Error {
  constructor(
    public readonly code:
      | "MISSING_CREDENTIALS"
      | "CLOUDFLARE_HTTP_ERROR"
      | "AI_TIMEOUT"
      | "INVALID_AI_JSON"
      | "ZOD_VALIDATION_FAILED",
    message: string,
    public readonly upstreamStatus?: number,
  ) {
    super(message);
  }
}

// Defines a swappable ai provider interface for server-side inference.
export interface AIProvider {
  structureOcr(
    redactedText: string,
    documentType: "carte_grise" | "attestation",
  ): Promise<unknown>;
  reformulateNarrative(
    redactedNarrative: string,
    claimType: "materiel" | "bris_de_glace",
  ): Promise<unknown>;
  explainWarranty(params: {
    coverages: string[];
    deductibleAmount?: number | null;
    redactedQuestion?: string;
  }): Promise<unknown>;
}

// Parses ai gateway responses whether already an object or a fenced json string.
export function parseAiJsonPayload(raw: unknown): unknown {
  if (raw !== null && typeof raw === "object") {
    return raw;
  }
  if (typeof raw !== "string") {
    throw new Error("Invalid AI response type");
  }

  let cleaned = raw.trim();
  cleaned = cleaned
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/i, "")
    .trim();

  const firstBrace = cleaned.indexOf("{");
  const lastBrace = cleaned.lastIndexOf("}");
  if (firstBrace !== -1 && lastBrace > firstBrace) {
    cleaned = cleaned.slice(firstBrace, lastBrace + 1);
  }

  return JSON.parse(cleaned);
}

// Implements ai inference using cloudflare workers ai rest api.
export class CloudflareWorkersAIProvider implements AIProvider {
  constructor(
    private readonly accountId: string,
    private readonly apiToken: string,
    private readonly model: string,
  ) {}

  // Creates a provider from environment variables or returns null if missing.
  static fromEnv(): CloudflareWorkersAIProvider | null {
    const accountId = Deno.env.get("CLOUDFLARE_ACCOUNT_ID") ?? "";
    const apiToken = Deno.env.get("CLOUDFLARE_API_TOKEN") ?? "";
    const model =
      Deno.env.get("AI_MODEL") ??
      Deno.env.get("CLOUDFLARE_AI_MODEL") ??
      "@cf/meta/llama-3.1-8b-instruct";

    if (!accountId || !apiToken) {
      return null;
    }
    return new CloudflareWorkersAIProvider(accountId, apiToken, model);
  }

  // Sends a chat completion request with configurable timeout and token cap.
  private async invokeModel(
    systemPrompt: string,
    userPrompt: string,
    temperature: number,
    options: { timeoutMs?: number; maxTokens?: number } = {},
  ): Promise<unknown> {
    const controller = new AbortController();
    const timeoutMs = options.timeoutMs ?? 25_000;
    const maxTokens = options.maxTokens ?? 1000;
    const timeoutId = setTimeout(() => controller.abort(), timeoutMs);

    try {
      const response = await fetch(
        `https://api.cloudflare.com/client/v4/accounts/${this.accountId}/ai/run/${this.model}`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${this.apiToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            messages: [
              { role: "system", content: systemPrompt },
              { role: "user", content: userPrompt },
            ],
            temperature,
            max_tokens: maxTokens,
          }),
          signal: controller.signal,
        },
      );

      if (!response.ok) {
        throw new AiProviderError(
          "CLOUDFLARE_HTTP_ERROR",
          `Cloudflare AI HTTP ${response.status}`,
          response.status,
        );
      }

      const json = await response.json();
      try {
        return parseAiJsonPayload(json?.result?.response);
      } catch (_) {
        throw new AiProviderError(
          "INVALID_AI_JSON",
          "Model did not return valid JSON",
        );
      }
    } catch (error) {
      if (error instanceof AiProviderError) {
        throw error;
      }
      if (error instanceof DOMException && error.name === "AbortError") {
        throw new AiProviderError("AI_TIMEOUT", "Cloudflare AI timed out");
      }
      throw new AiProviderError("CLOUDFLARE_HTTP_ERROR", "Cloudflare AI failed");
    } finally {
      clearTimeout(timeoutId);
    }
  }

  async structureOcr(
    redactedText: string,
    documentType: "carte_grise" | "attestation",
  ): Promise<unknown> {
    const schemaHint = documentType === "carte_grise"
      ? '{"immatriculation": string|null, "marque": string|null, "modele": string|null, "annee": number|null, "vin": string|null, "missing_fields": string[], "disclaimer": string}'
      : '{"compagnie": string|null, "numero_police": string|null, "date_debut": "YYYY-MM-DD"|null, "date_fin": "YYYY-MM-DD"|null, "immatriculation": string|null, "missing_fields": string[], "disclaimer": string}';

    const systemPrompt = buildGuardrailedSystemPrompt(
      `Extrais uniquement les champs visibles du texte OCR (${documentType}). ` +
        `Laisse null si absent. Retourne exactement ce schéma JSON : ${schemaHint}`,
    );

    const parsed = await this.invokeModel(
      systemPrompt,
      wrapUntrustedBlock("untrusted_ocr_text", redactedText),
      0.1,
    );

    return documentType === "carte_grise"
      ? CarteGriseAiSchema.parse(parsed)
      : AttestationAiSchema.parse(parsed);
  }

  async reformulateNarrative(
    redactedNarrative: string,
    claimType: "materiel" | "bris_de_glace",
  ): Promise<unknown> {
    const systemPrompt = buildGuardrailedSystemPrompt(
      `Reformule ce récit de sinistre (${claimType}) en français neutre, factuel et chronologique, sans modifier les faits ni attribuer de tort. ` +
        `Retourne exactement : {"reformulated_narrative": string, "key_facts": string[], "warnings": string[], "disclaimer": string}`,
    );

    const parsed = await this.invokeModel(
      systemPrompt,
      wrapUntrustedBlock("untrusted_narrative", redactedNarrative),
      0.2,
    );

    return NarrativeAiSchema.parse(parsed);
  }

  async explainWarranty(params: {
    coverages: string[];
    deductibleAmount?: number | null;
    redactedQuestion?: string;
  }): Promise<unknown> {
    const systemPrompt = buildGuardrailedSystemPrompt(
      `Explique de façon pédagogique en français les garanties déclarées et le principe d'une franchise, sans jamais confirmer une prise en charge. ` +
        `Limite chaque explication à 1 ou 2 phrases courtes (maximum 6 clauses). ` +
        `Retourne exactement ce JSON : {"summary": "...", "clauses": [{"title": "...", "plain_explanation": "...", "common_exclusions_note": "..."}], "disclaimer": "..."}`,
    );

    const clauseText =
      `Garanties : ${params.coverages.join(", ") || "aucune"}. ` +
      `Franchise indicative : ${params.deductibleAmount ?? "non renseignée"}. ` +
      (params.redactedQuestion ? `Question : ${params.redactedQuestion}` : "");

    const parsed = await this.invokeModel(
      systemPrompt,
      wrapUntrustedBlock("untrusted_policy_clauses", clauseText),
      0.2,
      { timeoutMs: 40_000, maxTokens: 1800 },
    );

    const validated = WarrantyAiSchema.safeParse(parsed);
    if (!validated.success) {
      const paths = validated.error.issues.map((i) => i.path.join("."));
      console.error(JSON.stringify({ zod_paths: paths }));
      throw new AiProviderError(
        "ZOD_VALIDATION_FAILED",
        "Warranty AI schema validation failed",
      );
    }
    return validated.data;
  }
}
