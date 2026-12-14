import React from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { isSupabaseConfigured } from './lib/supabase';
import { AuthProvider, useAuth } from './features/auth/AuthProvider';
import { LoginPage } from './features/auth/LoginPage';
import { StaffLayout } from './features/auth/StaffLayout';
import { DashboardPage } from './features/dashboard/DashboardPage';
import { ClaimsListPage } from './features/claims/ClaimsListPage';
import { ClaimDetailPage } from './features/claims/ClaimDetailPage';
import { AssistanceAdminPage } from './features/assistance/AssistanceAdminPage';

// Guards staff routes and blocks policyholder accounts from the web portal.
function ProtectedRoute({
  children,
  adminOnly = false,
}: {
  children: React.ReactNode;
  adminOnly?: boolean;
}) {
  const { session, profile, loading, signOut } = useAuth();

  if (loading) {
    return <p style={{ padding: 24 }}>Chargement de la session...</p>;
  }

  if (!session) {
    return <Navigate to="/login" replace />;
  }

  if (!profile || profile.role === 'assure') {
    return (
      <main style={{ padding: 24, maxWidth: 480, margin: '60px auto' }}>
        <div className="card">
          <h1>Accès refusé</h1>
          <p>
            Cet espace est réservé aux gestionnaires et administrateurs. Les
            assurés doivent utiliser l&apos;application mobile InsureFlow AI.
          </p>
          <button className="btn btn-primary" onClick={signOut}>
            Se déconnecter
          </button>
        </div>
      </main>
    );
  }

  if (adminOnly && profile.role !== 'admin') {
    return <Navigate to="/" replace />;
  }

  return <>{children}</>;
}

// Redirects authenticated staff away from the login screen.
function PublicLoginRoute() {
  const { session, profile, loading } = useAuth();
  if (loading) return null;
  if (session && profile && profile.role !== 'assure') {
    return <Navigate to="/" replace />;
  }
  return <LoginPage />;
}

// Configures the back-office router and configuration guard.
export function App() {
  if (!isSupabaseConfigured) {
    return (
      <main style={{ padding: 24 }}>
        <div className="card">
          <h1>Configuration Supabase manquante</h1>
          <p>
            Renseignez VITE_SUPABASE_URL et VITE_SUPABASE_PUBLISHABLE_KEY dans
            web/.env.local.
          </p>
        </div>
      </main>
    );
  }

  return (
    <AuthProvider>
      <BrowserRouter>
        <Routes>
          <Route path="/login" element={<PublicLoginRoute />} />
          <Route
            path="/"
            element={
              <ProtectedRoute>
                <StaffLayout />
              </ProtectedRoute>
            }
          >
            <Route index element={<DashboardPage />} />
            <Route path="dossiers" element={<ClaimsListPage />} />
            <Route path="dossiers/:id" element={<ClaimDetailPage />} />
            <Route
              path="assistance"
              element={
                <ProtectedRoute adminOnly>
                  <AssistanceAdminPage />
                </ProtectedRoute>
              }
            />
          </Route>
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  );
}

export default App;
