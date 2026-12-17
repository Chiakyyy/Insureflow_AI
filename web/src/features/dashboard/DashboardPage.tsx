import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { CheckCircle2, Clock, FileText, FolderOpen } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { useAuth } from '../auth/AuthProvider';
import { KpiStatCard } from '../../components/ui/KpiStatCard';
import { PolicyholderCell } from '../../components/ui/PolicyholderCell';
import { StatusBadge } from '../../components/ui/StatusBadge';
import {
  EmptyState,
  ErrorAlert,
  LoadingSkeleton,
} from '../../components/ui/FeedbackStates';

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
  const navigate = useNavigate();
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

  if (loading) return <LoadingSkeleton label="Chargement du tableau de bord..." />;
  if (error) {
    return <ErrorAlert message={error} onRetry={loadDashboard} />;
  }

  const countByStatus = (status: string) =>
    claims.filter((c) => c.status === status).length;
  const unassignedCount = claims.filter((c) => !c.assigned_handler_id).length;

  return (
    <div>
      <h1 style={{ marginTop: 0 }}>Tableau de bord</h1>
      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))',
          gap: 12,
          marginBottom: 20,
        }}
      >
        <KpiStatCard
          label="Total dossiers"
          value={claims.length}
          icon={<FolderOpen size={16} />}
          onClick={() => navigate('/dossiers')}
        />
        <KpiStatCard
          label={isAdmin ? 'Non assignés / À trier' : 'À vérifier'}
          value={
            isAdmin ? unassignedCount : countByStatus('en_verification')
          }
          icon={<FileText size={16} />}
          onClick={() => navigate('/dossiers')}
        />
        <KpiStatCard
          label="En cours & Pièces attendues"
          value={
            countByStatus('en_verification') +
            countByStatus('pieces_complementaires') +
            countByStatus('expertise')
          }
          icon={<Clock size={16} />}
        />
        <KpiStatCard
          label="Clôturés / Décision"
          value={
            countByStatus('cloture') +
            countByStatus('accepte_simulation') +
            countByStatus('refuse_simulation')
          }
          icon={<CheckCircle2 size={16} />}
        />
      </div>

      <div className="card">
        <h2 style={{ marginTop: 0, fontSize: 18 }}>Dossiers récents</h2>
        {claims.length === 0 ? (
          <EmptyState message="Aucun dossier dans votre périmètre." />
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
                  <td>
                    <strong>{c.reference}</strong>
                  </td>
                  <td>
                    <PolicyholderCell
                      displayName={c.owner_display_name}
                      email={c.owner_email}
                    />
                  </td>
                  <td>{c.claim_type}</td>
                  <td>
                    <StatusBadge status={c.status} />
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
