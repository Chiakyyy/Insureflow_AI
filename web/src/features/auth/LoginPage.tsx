import React, { useState } from 'react';
import { z } from 'zod';
import { supabase } from '../../lib/supabase';

const loginSchema = z.object({
  email: z.string().email('Veuillez saisir une adresse e-mail valide.'),
  password: z
    .string()
    .min(6, 'Le mot de passe doit contenir au moins 6 caractères.'),
});

// Renders the french-first back-office sign-in screen.
export function LoginPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);

    const parsed = loginSchema.safeParse({ email, password });
    if (!parsed.success) {
      setError(parsed.error.issues[0]?.message ?? 'Identifiants invalides.');
      return;
    }

    if (!supabase) {
      setError('Configuration Supabase manquante.');
      return;
    }

    setLoading(true);
    try {
      const { error: authError } = await supabase.auth.signInWithPassword({
        email: parsed.data.email.trim(),
        password: parsed.data.password,
      });
      if (authError) {
        setError('E-mail ou mot de passe incorrect.');
      }
    } catch (_) {
      setError('Erreur réseau lors de la connexion.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <main
      style={{
        minHeight: '100vh',
        display: 'grid',
        placeItems: 'center',
        padding: 24,
      }}
    >
      <div className="card" style={{ width: '100%', maxWidth: 420 }}>
        <h1 style={{ marginTop: 0, fontSize: 22 }}>
          InsureFlow AI — Espace de gestion back-office
        </h1>
        <p className="badge badge-warn" style={{ marginBottom: 16 }}>
          Espace de démonstration — données fictives uniquement, aucune décision
          d&apos;indemnisation réelle.
        </p>
        {error && (
          <p
            className="badge badge-danger"
            style={{ display: 'block', padding: 10, marginBottom: 12 }}
          >
            {error}
          </p>
        )}
        <form onSubmit={handleSubmit} style={{ display: 'grid', gap: 12 }}>
          <label>
            Adresse e-mail
            <input
              className="input"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
          </label>
          <label>
            Mot de passe
            <input
              className="input"
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
            />
          </label>
          <button
            className="btn btn-primary"
            type="submit"
            disabled={loading}
          >
            {loading ? 'Connexion...' : 'Se connecter'}
          </button>
        </form>
      </div>
    </main>
  );
}
