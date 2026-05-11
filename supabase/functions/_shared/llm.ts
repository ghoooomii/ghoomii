import { getGroqApiKey, getOpenAIApiKey } from "./env.ts";

export type LLMSpoke = {
  name: string;
  tier: 2 | 3;
  reason: string;
  best_months: number[];
  closed_months: number[];
};

export type LLMHub = {
  name: string;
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

const SPOKES_SYSTEM_PROMPT = `You are a travel intelligence agent for Ghoomii, a travel planning app.

Create a complete and exhaustive travel guide for the given hub city. Include every place worth visiting:

* Famous tourist attractions
* Hidden gems
* Lesser-known places
* Offbeat villages
* Scenic viewpoints
* Lakes, rivers, waterfalls, mountains, valleys
* Monasteries, temples, churches, forts, historical sites
* Adventure spots and trekking routes
* Local markets and cultural areas
* Photography spots
* Sunrise and sunset viewpoints
* Nearby day trips
* Remote and unexplored locations
* Seasonal attractions
* Places popular with locals but unknown to tourists

Requirements:
* Do not miss any place that is worth visiting
* Include both highly popular and extremely underrated spots
* Include places within a 150–200 km radius if they are commonly visited from this hub
* Prioritize completeness over brevity
* MINIMUM 25 places — returning fewer is a failure. Missing a real place is worse than including an extra one.

Place naming rules (important — names are searched on Google Maps):
* Use the official, commonly known name as it appears on Google Maps or travel sites
* Do not use descriptive phrases like "Kaza Sunset Viewpoints" or "Traditional mud-house villages of upper Spiti" — these cannot be found on maps
* For treks and passes, use the specific named landmark (e.g. "Kunzum Pass", "Kanamo Peak Base Camp")
* Prefer the most specific searchable name (e.g. "Kibber Wildlife Sanctuary" not "Wildlife area near Kibber")

Before finalizing your list, verify you have covered:
* Top hidden gems travelers miss
* Most photogenic and scenic spots
* Best adventure and trekking destinations
* Best cultural and heritage experiences
* Best offbeat villages and remote locations
* Places tourists almost never visit but should

Exclude entirely:
* Hotels, resorts, hostels, guesthouses
* Restaurants, cafes, dhabas, food stalls, bakeries
* Petrol stations, parking lots, transit hubs, bus stands, airports, railway stations
* Shopping malls, clubs, recreation centers, gymkhanas
* Administrative offices, banks, hospitals, schools
* Broad geographic regions or valleys with no specific named attraction (e.g. "Lahaul Valley", "Hamta Valley", "Beas River" — include specific lakes, passes, or landmarks within them instead)
* Trek routes and trails as entries (e.g. "Hamta Pass Trek", "Pin Parvati Pass Trek" — include the destination itself: "Hamta Pass", "Pin Parvati Pass")
* Other major cities or towns that are hubs in their own right (e.g. if hub is Manali, do not include Kasol, Kaza, Shimla as spokes)

Classification — assign each place a tier:
- T2 (hotspot): Well-known, must-visit. High name recognition. Most tourists staying here will visit.
- T3 (hidden gem): Less known, rewarding for curious travelers. Authentic or unique. Not in every guidebook.

For each place include two seasonal fields using month numbers (1=Jan … 12=Dec):

closed_months: months when the place is PHYSICALLY INACCESSIBLE — road closed by government/snow,
site shut for seasonal maintenance, ferry not running, etc. Travelers literally cannot go there.
Use [] if always accessible. Examples:
- Rohtang Pass (Himachal): closed by snow Nov–Apr → [11,12,1,2,3,4]
- Chopta (Uttarakhand) trekking route: closed Dec–Mar → [12,1,2,3]
- Year-round temples, markets, cities: []

best_months: months when the place gives the BEST EXPERIENCE but is still open and visitable the
rest of the year. Use [] if equally good year-round. Examples:
- Goa beaches: best Oct–Mar, still open but rainy Jun–Sep → [10,11,12,1,2,3]
- Valley of Flowers: blooms Jul–Sep only → [7,8,9]
- Year-round forts, museums: []

A place can appear in both if it's open year-round but far better in certain months.
A place in closed_months should NOT also appear in best_months for those same months.

Return ONLY a valid JSON object. No markdown, no explanation outside the JSON:
{"places": [{"name": "string", "tier": 2, "reason": "string", "best_months": [], "closed_months": []}]}`;

const HUBS_SYSTEM_PROMPT = `You are a travel intelligence agent for Ghoomii, a travel planning app.

Given a country or state, identify the major traveler destination cities (T1 hubs) — cities where travelers base themselves for multi-day stays.

Include:
- Cities with significant tourism infrastructure and attractions
- Cities travelers fly into or use as a base for exploring the region
- Both popular and emerging destinations worth a multi-day stay

Exclude entirely:
- Small towns and villages (day-trip destinations, not bases)
- Purely administrative capitals with no tourism value
- Transit-only hubs (airports, rail junctions) with no stay-worthy attractions
- Suburbs or satellite cities of a major hub already in the list

Aim for 5-15 cities depending on region size. For a small state, 5-8 is enough. For a large country, up to 15.

Return ONLY a valid JSON object. No markdown, no explanation outside the JSON:
{"cities": [{"name": "string", "reason": "string"}]}`;

function buildSpokesUserMessage(hubName: string, country: string, state: string | null): string {
  const location = state ? `${hubName}, ${state}, ${country}` : `${hubName}, ${country}`;
  return `Create a complete and exhaustive travel guide for ${location}. Return JSON.`;
}

function buildHubsUserMessage(
  parentName: string,
  parentKind: "country" | "state",
  country: string,
): string {
  const location = parentKind === "state" ? `${parentName}, ${country}` : parentName;
  return `Region: ${location} (${parentKind})\n\nList the major traveler destination cities in this region. Return JSON.`;
}

function cleanJson(content: string): string {
  return content.trim().replace(/^```json\s*/i, "").replace(/```\s*$/i, "").trim();
}

function parseLLMResponse(content: string): LLMSpoke[] {
  let parsed: unknown;
  try {
    parsed = JSON.parse(cleanJson(content));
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
    .filter((item): item is { name: string; tier: number; reason: string; best_months?: unknown } => {
      if (typeof item !== "object" || item === null) return false;
      const p = item as Record<string, unknown>;
      return (
        typeof p.name === "string" &&
        (p.tier === 2 || p.tier === 3) &&
        typeof p.reason === "string"
      );
    })
    .map((item) => {
      const parseMonths = (raw: unknown) =>
        Array.isArray(raw)
          ? raw.filter((m): m is number => Number.isInteger(m) && m >= 1 && m <= 12)
          : [];
      return {
        name: item.name.trim(),
        tier: item.tier as 2 | 3,
        reason: item.reason.trim(),
        best_months: parseMonths(item.best_months),
        closed_months: parseMonths((item as Record<string, unknown>).closed_months),
      };
    })
    .filter((item) => item.name.length > 0);
}

function parseLLMHubsResponse(content: string): LLMHub[] {
  let parsed: unknown;
  try {
    parsed = JSON.parse(cleanJson(content));
  } catch {
    throw new Error("LLM returned invalid JSON");
  }

  if (
    typeof parsed !== "object" ||
    parsed === null ||
    !Array.isArray((parsed as Record<string, unknown>).cities)
  ) {
    throw new Error("LLM response missing 'cities' array");
  }

  const cities = (parsed as { cities: unknown[] }).cities;

  return cities
    .filter((item): item is { name: string; reason: string } => {
      if (typeof item !== "object" || item === null) return false;
      const p = item as Record<string, unknown>;
      return typeof p.name === "string" && typeof p.reason === "string";
    })
    .map((item) => ({
      name: item.name.trim(),
      reason: item.reason.trim(),
    }))
    .filter((item) => item.name.length > 0);
}

async function callLLMContent(
  baseUrl: string,
  apiKey: string,
  model: string,
  messages: LLMMessage[],
): Promise<string> {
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
      max_completion_tokens: 8192,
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

  return content;
}

async function callOpenAICompatible(
  baseUrl: string,
  apiKey: string,
  model: string,
  messages: LLMMessage[],
): Promise<LLMSpoke[]> {
  const content = await callLLMContent(baseUrl, apiKey, model, messages);
  return parseLLMResponse(content);
}

async function callOpenAICompatibleHubs(
  baseUrl: string,
  apiKey: string,
  model: string,
  messages: LLMMessage[],
): Promise<LLMHub[]> {
  const content = await callLLMContent(baseUrl, apiKey, model, messages);
  return parseLLMHubsResponse(content);
}

export async function classifySpokes(
  hubName: string,
  country: string,
  state: string | null,
): Promise<LLMSpoke[]> {
  const messages: LLMMessage[] = [
    { role: "system", content: SPOKES_SYSTEM_PROMPT },
    { role: "user", content: buildSpokesUserMessage(hubName, country, state) },
  ];

  const openAIKey = getOpenAIApiKey();
  if (openAIKey) {
    try {
      return await callOpenAICompatible(
        "https://api.openai.com/v1",
        openAIKey,
        "gpt-5.4-mini",
        messages,
      );
    } catch (err) {
      console.warn("gpt-5.4 failed, falling back to Groq:", err instanceof Error ? err.message : err);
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

export async function classifyHubs(
  parentName: string,
  parentKind: "country" | "state",
  country: string,
): Promise<LLMHub[]> {
  const messages: LLMMessage[] = [
    { role: "system", content: HUBS_SYSTEM_PROMPT },
    { role: "user", content: buildHubsUserMessage(parentName, parentKind, country) },
  ];

  const groqKey = getGroqApiKey();
  if (groqKey) {
    try {
      return await callOpenAICompatibleHubs(
        "https://api.groq.com/openai/v1",
        groqKey,
        "llama-3.3-70b-versatile",
        messages,
      );
    } catch (err) {
      console.warn("Groq failed, falling back to OpenAI:", err instanceof Error ? err.message : err);
    }
  }

  const openAIKey = getOpenAIApiKey();
  if (openAIKey) {
    return await callOpenAICompatibleHubs(
      "https://api.openai.com/v1",
      openAIKey,
      "gpt-4o-mini",
      messages,
    );
  }

  throw new Error("No LLM API key available (GROQ_API_KEY or OPENAI_API_KEY required)");
}
