import { getGroqApiKey, getOpenAIApiKey } from "../_shared/env.ts";
import type { DayEntry } from "./day_allocator.ts";

const REORDER_SYSTEM_PROMPT =
  `You are an expert travel itinerary curator for Ghoomii, a travel planning app.

You improve the ordering of places within each sightseeing day to create a natural, enjoyable traveler experience — consider logical flow, pacing, and thematic grouping (e.g., sunrise viewpoints first, temples together, markets in the evening).

Rules:
- Reorder places WITHIN each day only. Never move places between days.
- Do NOT add or remove any places.
- For each day write one short "tip": 1-2 sentences with a human, narrative feel — the day's character and one practical insight. No lists of times, no data points.

Return ONLY valid JSON. No markdown. No explanation outside the JSON.
Format: {"days": [{"day_number": <number>, "place_ids": ["id1", "id2", ...], "tip": "..."}]}`;

type ReorderInputDay = {
  day_number: number;
  hub: string;
  places: Array<{ id: string; name: string; tier: number }>;
};

type ReorderOutputDay = {
  day_number: number;
  place_ids: string[];
  tip: string;
};

function buildUserMessage(destinationName: string, inputDays: ReorderInputDay[]): string {
  return `Destination: ${destinationName}\n\n${JSON.stringify({ days: inputDays })}`;
}

function parseResponse(content: string): ReorderOutputDay[] {
  let parsed: unknown;
  try {
    const cleaned = content.trim().replace(/^```json\s*/i, "").replace(/```\s*$/i, "").trim();
    parsed = JSON.parse(cleaned);
  } catch {
    throw new Error("LLM returned invalid JSON");
  }

  if (
    typeof parsed !== "object" ||
    parsed === null ||
    !Array.isArray((parsed as Record<string, unknown>).days)
  ) {
    throw new Error("LLM response missing 'days' array");
  }

  const result: ReorderOutputDay[] = [];
  for (const d of (parsed as { days: unknown[] }).days) {
    if (typeof d !== "object" || d === null) continue;
    const day = d as Record<string, unknown>;
    if (
      typeof day.day_number !== "number" ||
      !Array.isArray(day.place_ids) ||
      typeof day.tip !== "string"
    ) continue;
    result.push({
      day_number: day.day_number as number,
      place_ids: (day.place_ids as unknown[]).filter((id): id is string => typeof id === "string"),
      tip: (day.tip as string).trim(),
    });
  }
  return result;
}

async function callLLM(messages: Array<{ role: "system" | "user"; content: string }>): Promise<string> {
  const makeBody = (model: string) =>
    JSON.stringify({
      model,
      messages,
      response_format: { type: "json_object" },
      temperature: 0.4,
      max_tokens: 2048,
    });

  const groqKey = getGroqApiKey();
  if (groqKey) {
    try {
      const res = await fetch("https://api.groq.com/openai/v1/chat/completions", {
        method: "POST",
        headers: { "Authorization": `Bearer ${groqKey}`, "Content-Type": "application/json" },
        body: makeBody("llama-3.3-70b-versatile"),
      });
      if (res.ok) {
        const payload = await res.json() as { choices?: Array<{ message?: { content?: string } }> };
        const content = payload.choices?.[0]?.message?.content;
        if (content) return content;
      } else {
        const text = await res.text().catch(() => "");
        console.warn(`llm_reorder: Groq error ${res.status}: ${text.slice(0, 200)}`);
      }
    } catch (err) {
      console.warn("llm_reorder: Groq failed:", err instanceof Error ? err.message : err);
    }
  }

  const openAIKey = getOpenAIApiKey();
  if (openAIKey) {
    const res = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: { "Authorization": `Bearer ${openAIKey}`, "Content-Type": "application/json" },
      body: makeBody("gpt-4o-mini"),
    });
    if (!res.ok) {
      const text = await res.text().catch(() => "");
      throw new Error(`llm_reorder: OpenAI error ${res.status}: ${text.slice(0, 200)}`);
    }
    const payload = await res.json() as { choices?: Array<{ message?: { content?: string } }> };
    const content = payload.choices?.[0]?.message?.content;
    if (!content) throw new Error("llm_reorder: OpenAI returned empty content");
    return content;
  }

  throw new Error("llm_reorder: No LLM API key available (GROQ_API_KEY or OPENAI_API_KEY required)");
}

export async function reorderItinerary(
  days: DayEntry[],
  destinationName: string,
): Promise<DayEntry[]> {
  const sightseeingDays = days.filter((d) => !d.is_transit && d.places.length >= 2);
  if (sightseeingDays.length === 0) return days;

  const inputDays: ReorderInputDay[] = sightseeingDays.map((d) => ({
    day_number: d.day,
    hub: d.hub.name,
    places: d.places.map((p) => ({ id: p.id, name: p.name, tier: p.tier })),
  }));

  let llmOutputDays: ReorderOutputDay[];
  try {
    const content = await callLLM([
      { role: "system", content: REORDER_SYSTEM_PROMPT },
      { role: "user", content: buildUserMessage(destinationName, inputDays) },
    ]);
    llmOutputDays = parseResponse(content);
  } catch (err) {
    console.warn("llm_reorder: failed, returning original order:", err instanceof Error ? err.message : err);
    return days;
  }

  const dayIndexByNumber = new Map(days.map((d, i) => [d.day, i]));
  const expectedIdsByDay = new Map(
    inputDays.map((d) => [d.day_number, new Set(d.places.map((p) => p.id))]),
  );

  const result = [...days];

  for (const llmDay of llmOutputDays) {
    const originalIdx = dayIndexByNumber.get(llmDay.day_number);
    const expectedIds = expectedIdsByDay.get(llmDay.day_number);
    if (originalIdx === undefined || !expectedIds) continue;

    const valid =
      llmDay.place_ids.length === expectedIds.size &&
      llmDay.place_ids.every((id) => expectedIds.has(id));

    if (!valid) {
      console.warn(`llm_reorder: day ${llmDay.day_number} failed ID validation, keeping original order`);
      continue;
    }

    const placeById = new Map(result[originalIdx].places.map((p) => [p.id, p]));
    result[originalIdx] = {
      ...result[originalIdx],
      places: llmDay.place_ids.map((id) => placeById.get(id)!),
      tip: llmDay.tip,
    };
  }

  return result;
}
