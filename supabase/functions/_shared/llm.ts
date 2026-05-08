import { getGroqApiKey, getOpenAIApiKey } from "./env.ts";

export type LLMSpoke = {
  name: string;
  tier: 2 | 3;
  reason: string;
};

type LLMMessage = {
  role: "system" | "user";
  content: string;
};

type OpenAICompatibleResponse = {
  choices?: Array<{
    message?: {
      content?: string;
    };
  }>;
};

const SYSTEM_PROMPT = `You are a travel intelligence agent for Ghoomii, a travel planning app.

Given a T1 hub city, identify the best places travelers should visit as day trips.

Classification:
- T2 (hotspot): Well-known, must-visit. High name recognition. Most tourists staying here will visit.
- T3 (hidden gem): Less known, rewarding for curious travelers. Authentic or unique. Not in every guidebook.

Exclude entirely:
- Hotels, resorts, hostels
- Restaurants, cafes, dhabas, food stalls
- Petrol stations, parking lots, transit hubs, bus stands, airports
- Shopping malls (unless an iconic cultural market)
- Administrative offices, banks, hospitals

Traveler logic rules:
- Prioritize where travelers actually go, not administrative district boundaries
- A site 45 minutes away belongs to this hub regardless of which district it falls in
- Aim for 8-12 places total, roughly 60% T2 and 40% T3

Return ONLY a valid JSON object. No markdown, no explanation outside the JSON:
{"places": [{"name": "string", "tier": 2, "reason": "string"}]}`;

function buildUserMessage(hubName: string, country: string, state: string | null): string {
  const location = state ? `${hubName}, ${state}, ${country}` : `${hubName}, ${country}`;
  return `Hub city: ${location}\n\nList the best day-trip places near this hub. Return JSON.`;
}

function parseLLMResponse(content: string): LLMSpoke[] {
  const cleaned = content.trim().replace(/^```json\s*/i, "").replace(/```\s*$/i, "").trim();

  let parsed: unknown;
  try {
    parsed = JSON.parse(cleaned);
  } catch {
    throw new Error("LLM returned invalid JSON");
  }

  if (
    typeof parsed !== "object" ||
    parsed === null ||
    !Array.isArray((parsed as Record<string, unknown>).places)
  ) {
    throw new Error("LLM response missing 'places' array");
  }

  const places = (parsed as { places: unknown[] }).places;

  return places
    .filter((item): item is { name: string; tier: number; reason: string } => {
      if (typeof item !== "object" || item === null) return false;
      const p = item as Record<string, unknown>;
      return (
        typeof p.name === "string" &&
        (p.tier === 2 || p.tier === 3) &&
        typeof p.reason === "string"
      );
    })
    .map((item) => ({
      name: item.name.trim(),
      tier: item.tier as 2 | 3,
      reason: item.reason.trim(),
    }))
    .filter((item) => item.name.length > 0);
}

async function callOpenAICompatible(
  baseUrl: string,
  apiKey: string,
  model: string,
  messages: LLMMessage[],
): Promise<LLMSpoke[]> {
  const res = await fetch(`${baseUrl}/chat/completions`, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      messages,
      response_format: { type: "json_object" },
      temperature: 0.3,
      max_tokens: 2048,
    }),
  });

  if (!res.ok) {
    const body = await res.text().catch(() => "");
    throw new Error(`LLM API error ${res.status}: ${body.slice(0, 200)}`);
  }

  const payload = await res.json() as OpenAICompatibleResponse;
  const content = payload.choices?.[0]?.message?.content;

  if (!content) {
    throw new Error("LLM returned empty content");
  }

  return parseLLMResponse(content);
}

export async function classifySpokes(
  hubName: string,
  country: string,
  state: string | null,
): Promise<LLMSpoke[]> {
  const messages: LLMMessage[] = [
    { role: "system", content: SYSTEM_PROMPT },
    { role: "user", content: buildUserMessage(hubName, country, state) },
  ];

  const openAIKey = getOpenAIApiKey();
  if (openAIKey) {
    try {
      return await callOpenAICompatible(
        "https://api.openai.com/v1",
        openAIKey,
        "gpt-4o-mini",
        messages,
      );
    } catch (err) {
      console.warn("OpenAI failed, falling back to Groq:", err instanceof Error ? err.message : err);
    }
  }

  const groqKey = getGroqApiKey();
  if (groqKey) {
    return await callOpenAICompatible(
      "https://api.groq.com/openai/v1",
      groqKey,
      "llama-3.3-70b-versatile",
      messages,
    );
  }

  throw new Error("No LLM API key available (OPENAI_API_KEY or GROQ_API_KEY required)");
}
