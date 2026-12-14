import { NavLink, Outlet } from 'react-router-dom';
import {
  FileText,
  LayoutDashboard,
  LogOut,
  MapPin,
} from 'lucide-react';
import { useAuth } from './AuthProvider';

// Renders the protected sidebar layout for authorized staff accounts.
export function StaffLayout() {
  const { profile, user, signOut } = useAuth();
  const isAdmin = profile?.role === 'admin';

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <div>
          <strong style={{ fontSize: 16 }}>InsureFlow AI</strong>
          <div style={{ fontSize: 12, color: 'var(--text-muted)', marginTop: 4 }}>
            {profile?.display_name ?? user?.email}
          </div>
          <span className="badge" style={{ marginTop: 6 }}>
            {isAdmin ? 'Administrateur' : 'Gestionnaire'}
          </span>
        </div>

        <nav style={{ display: 'grid', gap: 4 }}>
          <NavLink to="/" end className="nav-link">
            <LayoutDashboard size={16} />
            Tableau de bord
          </NavLink>
          <NavLink to="/dossiers" className="nav-link">
            <FileText size={16} />
            Dossiers sinistres
          </NavLink>
          {isAdmin && (
            <NavLink to="/assistance" className="nav-link">
              <MapPin size={16} />
              Référentiel assistance
            </NavLink>
          )}
        </nav>

        <div style={{ marginTop: 'auto' }}>
          <button className="btn" onClick={signOut} style={{ width: '100%' }}>
            <LogOut size={16} />
            Se déconnecter
          </button>
        </div>
      </aside>

      <main className="main-content">
        <Outlet />
      </main>
    </div>
  );
}
