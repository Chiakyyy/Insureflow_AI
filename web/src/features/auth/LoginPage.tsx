import React, { useState } from 'react';
import { ShieldCheck } from 'lucide-react';
import { z } from 'zod';
import { supabase } from '../../lib/supabase';

const loginSchema = z.object({
  email: z.string().email('Veuillez saisir une adresse e-mail valide.'),
  password: z
    .string()
    .min(6, 'Le mot de passe doit contenir au moins 6 caractères.'),
});

// Renders the split-screen french back-office sign-in page.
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
        gridTemplateColumns: 'repeat(auto-fit, minmax(340px, 1fr))',
      }}
    >
      <section
        style={{
          background: 'linear-gradient(135deg, #0f172a 0%, #1e293b 100%)',
          color: '#ffffff',
          padding: 48,
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'center',
          gap: 16,
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <ShieldCheck size={28} color="#0d9488" />
          <strong style={{ fontSize: 20 }}>InsureFlow AI</strong>
        </div>
        <h1 style={{ margin: 0, fontSize: 30, lineHeight: 1.2 }}>
          Espace de gestion back-office
        </h1>
        <p style={{ color: 'rgba(255,255,255,0.78)', maxWidth: 440, margin: 0 }}>
          Portail réservé aux gestionnaires et administrateurs habilités pour
          l&apos;instruction des dossiers de sinistres automobiles.
        </p>
        <span
          className="badge badge-warn"
          style={{ alignSelf: 'flex-start', marginTop: 8 }}
        >
          Espace de démonstration — données fictives uniquement, aucune décision
          d&apos;indemnisation réelle.
        </span>
      </section>

      <section
        style={{
          display: 'grid',
          placeItems: 'center',
          padding: 32,
          background: 'var(--color-bg)',
        }}
      >
        <div className="card" style={{ width: '100%', maxWidth: 400 }}>
          <h2 style={{ marginTop: 0, fontSize: 20 }}>Connexion</h2>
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
      </section>
    </main>
  );
}
