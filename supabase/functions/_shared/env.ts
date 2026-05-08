let cachedGooglePlacesApiKey: string | null | undefined;
let cachedOpenAIApiKey: string | null | undefined;
let cachedGroqApiKey: string | null | undefined;

function readEnvFileValue(
  relativePath: string,
  key: string,
): string | null {
  try {
    const envUrl = new URL(relativePath, import.meta.url);
    const envText = Deno.readTextFileSync(envUrl);

    for (const rawLine of envText.split(/\r?\n/)) {
      const line = rawLine.trim();

      if (!line || line.startsWith("#")) {
        continue;
      }

      const separatorIndex = line.indexOf("=");

      if (separatorIndex === -1) {
        continue;
      }

      const currentKey = line.slice(0, separatorIndex).trim();

      if (currentKey !== key) {
        continue;
      }

      const value = line.slice(separatorIndex + 1).trim();
      return value.length > 0 ? value : null;
    }
  } catch (_) {
    return null;
  }

  return null;
}

export function getGooglePlacesApiKey(): string | null {
  if (cachedGooglePlacesApiKey !== undefined) {
    return cachedGooglePlacesApiKey;
  }

  cachedGooglePlacesApiKey =
    // Deno.env.get("GOOGLE_PLACES_API_KEY") ??
    // readEnvFileValue("../../.env.local", "GOOGLE_PLACES_API_KEY");
    "AIzaSyBStgxGzYwitLeXHTSSWMaguJ4pxsnD-dk";

  return cachedGooglePlacesApiKey;
}

export function requireGooglePlacesApiKey(): string {
  const apiKey = getGooglePlacesApiKey();

  if (!apiKey) {
    throw new Error("Missing GOOGLE_PLACES_API_KEY secret");
  }

  return apiKey;
}

export function getOpenAIApiKey(): string | null {
  if (cachedOpenAIApiKey !== undefined) {
    return cachedOpenAIApiKey;
  }

  cachedOpenAIApiKey =
    Deno.env.get("OPENAI_API_KEY") ??
    readEnvFileValue("../../.env.local", "OPENAI_API_KEY");

  return cachedOpenAIApiKey;
}

export function requireOpenAIApiKey(): string {
  const apiKey = getOpenAIApiKey();

  if (!apiKey) {
    throw new Error("Missing OPENAI_API_KEY secret");
  }

  return apiKey;
}

export function getGroqApiKey(): string | null {
  if (cachedGroqApiKey !== undefined) {
    return cachedGroqApiKey;
  }

  cachedGroqApiKey =
    Deno.env.get("GROQ_API_KEY") ??
    readEnvFileValue("../../.env.local", "GROQ_API_KEY");

  return cachedGroqApiKey;
}

export function requireGroqApiKey(): string {
  const apiKey = getGroqApiKey();

  if (!apiKey) {
    throw new Error("Missing GROQ_API_KEY secret");
  }

  return apiKey;
}
