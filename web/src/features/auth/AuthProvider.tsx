import React, { createContext, useContext, useEffect, useState } from 'react';
import type { Session, User } from '@supabase/supabase-js';
import { isSupabaseConfigured, supabase } from '../../lib/supabase';

export interface StaffProfile {
  id: string;
  role: 'assure' | 'gestionnaire' | 'admin';
  display_name: string | null;
}

interface AuthContextValue {
  session: Session | null;
  user: User | null;
  profile: StaffProfile | null;
  loading: boolean;
  signOut: () => Promise<void>;
}

const AuthContext = createContext<AuthContextValue>({
  session: null,
  user: null,
  profile: null,
  loading: true,
  signOut: async () => {},
});

// Manages supabase auth session and staff profile lookup for the web portal.
export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<StaffProfile | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!isSupabaseConfigured || !supabase) {
      setLoading(false);
      return;
    }

    const loadProfile = async (currentSession: Session | null) => {
      setSession(currentSession);
      if (!currentSession) {
        setProfile(null);
        setLoading(false);
        return;
      }

      const { data } = await supabase!
        .from('profiles')
        .select('id, role, display_name')
        .eq('id', currentSession.user.id)
        .maybeSingle();

      setProfile((data as StaffProfile | null) ?? null);
      setLoading(false);
    };

    supabase.auth.getSession().then(({ data }) => {
      loadProfile(data.session);
    });

    const { data: listener } = supabase.auth.onAuthStateChange(
      (_event, nextSession) => {
        loadProfile(nextSession);
      },
    );

    return () => {
      listener.subscription.unsubscribe();
    };
  }, []);

  const signOut = async () => {
    if (supabase) {
      await supabase.auth.signOut();
    }
    setSession(null);
    setProfile(null);
  };

  return (
    <AuthContext.Provider
      value={{
        session,
        user: session?.user ?? null,
        profile,
        loading,
        signOut,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

// Returns the current staff authentication context.
export function useAuth() {
  return useContext(AuthContext);
}
