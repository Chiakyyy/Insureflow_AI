import { createClient } from '@supabase/supabase-js';

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const supabasePublishableKey = import.meta.env
  .VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;

// Exposes whether required public supabase environment variables are present.
export const isSupabaseConfigured = Boolean(
  supabaseUrl && supabasePublishableKey,
);

// Initializes the browser supabase client using public publishable keys only.
export const supabase = isSupabaseConfigured
  ? createClient(supabaseUrl!, supabasePublishableKey!)
  : null;
