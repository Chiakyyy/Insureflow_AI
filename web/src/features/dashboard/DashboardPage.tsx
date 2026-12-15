import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { supabase } from '../../lib/supabase';
import { useAuth } from '../auth/AuthProvider';

interface ClaimSummary {
  id: string;
  reference: string;
  owner_id: string;
  claim_type: string;
  status: string;
  incident_at: string;
  assigned_handler_id: string | null;
  owner_display_name: string | null;
  owner_email: string | null;
}

// Displays staff KPIs and the eight most recent claims in scope.
export function DashboardPage() {
  const { profile } = useAuth();
  const isAdmin = profile?.role === 'admin';
  const [claims, setClaims] = useState<ClaimSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadDashboard = async () => {
    if (!supabase) return;
    setLoading(true);
    setError(null);
    try {
      const { data, error: queryError } = await supabase
        .from('claims')
        .select(
          'id, reference, owner_id, claim_type, status, incident_at, assigned_handler_id',
        )
        .order('created_at', { ascending: false })
        .limit(100);

      if (queryError) throw queryError;
      const rawClaims = (data ?? []) as Omit<
        ClaimSummary,
        'owner_display_name' | 'owner_email'
      >[];

      const uniqueOwnerIds = Array.from(
        new Set(rawClaims.map((c) => c.owner_id)),
      );
      const profileMap = new Map<
        string,
        { display_name: string | null; email: string | null }
      >();

      if (uniqueOwnerIds.length > 0) {
        const { data: profiles } = await supabase
          .from('profiles')
          .select('id, display_name, email')
          .in('id', uniqueOwnerIds);

        for (const p of profiles ?? []) {
          profileMap.set(p.id, {
            display_name: p.display_name,
            email: p.email,
          });
        }
      }

      setClaims(
        rawClaims.map((c) => {
          const owner = profileMap.get(c.owner_id);
          return {
            ...c,
            owner_display_name: owner?.display_name ?? null,
            owner_email: owner?.email ?? null,
          };
        }),
      );
    } catch (_) {
      setError('Impossible de charger le tableau de bord.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadDashboard();
  }, []);

  if (loading) return <p>Chargement du tableau de bord...</p>;
  if (error) {
    return (
      <div className="card">
        <p>{error}</p>
        <button className="btn" onClick={loadDashboard}>
          Réessayer
        </button>
      </div>
    );
  }

  const countByStatus = (status: string) =>
    claims.filter((c) => c.status === status).length;
  const unassignedCount = claims.filter((c) => !c.assigned_handler_id).length;

  return (
    <div>
      <h1>Tableau de bord</h1>
      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))',
          gap: 12,
          marginBottom: 20,
        }}
      >
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>À vérifier</div>
          <strong style={{ fontSize: 24 }}>{countByStatus('en_verification')}</strong>
        </div>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>Pièces demandées</div>
          <strong style={{ fontSize: 24 }}>{countByStatus('pieces_complementaires')}</strong>
        </div>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>En expertise</div>
          <strong style={{ fontSize: 24 }}>{countByStatus('expertise')}</strong>
        </div>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>Décision en cours</div>
          <strong style={{ fontSize: 24 }}>{countByStatus('decision_en_cours')}</strong>
        </div>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>Clôturés</div>
          <strong style={{ fontSize: 24 }}>{countByStatus('cloture')}</strong>
        </div>
        {isAdmin && (
          <div className="card">
            <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>Non assignés</div>
            <strong style={{ fontSize: 24 }}>{unassignedCount}</strong>
          </div>
        )}
      </div>

      <div className="card">
        <h2 style={{ marginTop: 0, fontSize: 18 }}>Dossiers récents</h2>
        {claims.length === 0 ? (
          <p>Aucun dossier dans votre périmètre.</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Référence</th>
                <th>Assuré</th>
                <th>Type</th>
                <th>Statut</th>
                <th>Date sinistre</th>
                <th>Action</th>
              </tr>
            </thead>
            <tbody>
              {claims.slice(0, 8).map((c) => (
                <tr key={c.id}>
                  <td>{c.reference}</td>
                  <td>
                    {c.owner_display_name ? (
                      <div>
                        <strong>{c.owner_display_name}</strong>
                        <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                          {c.owner_email ?? ''}
                        </div>
                      </div>
                    ) : (
                      <div>
                        <span>{c.owner_email ?? '—'}</span>
                        <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                          Nom non renseigné
                        </div>
                      </div>
                    )}
                  </td>
                  <td>{c.claim_type}</td>
                  <td>
                    <span className="badge">{c.status}</span>
                  </td>
                  <td>{c.incident_at.split('T')[0]}</td>
                  <td>
                    <Link to={`/dossiers/${c.id}`}>Ouvrir</Link>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
