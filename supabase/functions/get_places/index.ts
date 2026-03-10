import { serve } from "https://deno.land/std/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js";

serve(async (req) => {
  const url = new URL(req.url);

  const id = url.searchParams.get("id");
  const parent = url.searchParams.get("parent");
  
})