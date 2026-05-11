import { classifySpokes } from "./supabase/functions/_shared/llm.ts";

const places = await classifySpokes("Manali", "India", "Himachal Pradesh");
places.forEach((p, i) => console.log(`${i + 1}. [T${p.tier}] ${p.name}`));
console.log(`\nTotal: ${places.length}`);
