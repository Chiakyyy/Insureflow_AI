import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { supabase } from '../../lib/supabase';
import { useAuth } from '../auth/AuthProvider';

interface ClaimRow {
  id: string;
  reference: string;
  owner_id: string;
  claim_type: string;
  status: string;
  incident_at: string;
  is_out_of_policy_dates: boolean;
  assigned_handler_id: string | null;
  updated_at: string;
  owner_display_name: string | null;
  owner_email: string | null;
}

const PAGE_SIZE = 20;

// Displays server-paginated claims with reference, status, and type filters.
export function ClaimsListPage() {
  const { profile } = useAuth();
  const isAdmin = profile?.role === 'admin';

  const [claims, setClaims] = useState<ClaimRow[]>([]);
  const [page, setPage] = useState(0);
  const [hasMore, setHasMore] = useState(true);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [searchRef, setSearchRef] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [typeFilter, setTypeFilter] = useState('');
  const [assignFilter, setAssignFilter] = useState('');

  const loadClaims = async (targetPage: number) => {
    if (!supabase) return;
    setLoading(true);
    setError(null);
    try {
      const from = targetPage * PAGE_SIZE;
      const to = from + PAGE_SIZE - 1;

      let query = supabase
        .from('claims')
        .select(
          'id, reference, owner_id, claim_type, status, incident_at, is_out_of_policy_dates, assigned_handler_id, updated_at',
        );

      if (statusFilter) {
        query = query.eq('status', statusFilter);
      }
      if (typeFilter) {
        query = query.eq('claim_type', typeFilter);
      }
      if (isAdmin && assignFilter === 'unassigned') {
        query = query.is('assigned_handler_id', null);
      } else if (isAdmin && assignFilter === 'assigned') {
        query = query.not('assigned_handler_id', 'is', null);
      }

      const { data, error: queryError } = await query
        .order('created_at', { ascending: false })
        .range(from, to);

      if (queryError) throw queryError;
      const rawRows = (data ?? []) as Omit<
        ClaimRow,
        'owner_display_name' | 'owner_email'
      >[];

      const uniqueOwnerIds = Array.from(
        new Set(rawRows.map((r) => r.owner_id)),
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

      const needle = searchRef.trim().toLowerCase();
      const enriched = rawRows
        .map((r) => {
          const owner = profileMap.get(r.owner_id);
          return {
            ...r,
            owner_display_name: owner?.display_name ?? null,
            owner_email: owner?.email ?? null,
          };
        })
        .filter((r) => {
          if (!needle) return true;
          return (
            r.reference.toLowerCase().includes(needle) ||
            (r.owner_display_name ?? '').toLowerCase().includes(needle) ||
            (r.owner_email ?? '').toLowerCase().includes(needle)
          );
        });

      setClaims(enriched);
      setHasMore(rawRows.length === PAGE_SIZE);
      setPage(targetPage);
    } catch (_) {
      setError('Impossible de charger la liste des dossiers.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadClaims(0);
  }, [statusFilter, typeFilter, assignFilter]);

  return (
    <div>
      <h1>Dossiers sinistres</h1>
      <div
        className="card"
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))',
          gap: 10,
        }}
      >
        <input
          className="input"
          placeholder="Rechercher référence, nom ou e-mail..."
          value={searchRef}
          onChange={(e) => setSearchRef(e.target.value)}
        />
        <select
          className="select"
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
        >
          <option value="">Tous les statuts</option>
          <option value="declare">Déclaré</option>
          <option value="en_verification">En vérification</option>
          <option value="pieces_complementaires">Pièces demandées</option>
          <option value="expertise">Expertise</option>
          <option value="decision_en_cours">Décision en cours</option>
          <option value="accepte_simulation">Accepté (simulation)</option>
          <option value="refuse_simulation">Refusé (simulation)</option>
          <option value="cloture">Clôturé</option>
        </select>
        <select
          className="select"
          value={typeFilter}
          onChange={(e) => setTypeFilter(e.target.value)}
        >
          <option value="">Tous les types</option>
          <option value="materiel">Matériel</option>
          <option value="bris_de_glace">Bris de glace</option>
        </select>
        {isAdmin && (
          <select
            className="select"
            value={assignFilter}
            onChange={(e) => setAssignFilter(e.target.value)}
          >
            <option value="">Toutes assignations</option>
            <option value="unassigned">Non assignés</option>
            <option value="assigned">Assignés</option>
          </select>
        )}
        <button className="btn btn-primary" onClick={() => loadClaims(0)}>
          Filtrer
        </button>
      </div>

      <div className="card">
        {loading ? (
          <p>Chargement...</p>
        ) : error ? (
          <div>
            <p>{error}</p>
            <button className="btn" onClick={() => loadClaims(page)}>
              Réessayer
            </button>
          </div>
        ) : claims.length === 0 ? (
          <p>Aucun dossier trouvé.</p>
        ) : (
          <>
            <table>
              <thead>
                <tr>
                  <th>Référence</th>
                  <th>Type</th>
                  <th>Statut</th>
                  <th>Date sinistre</th>
                  <th>Assignation</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                {claims.map((c) => (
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
                    <td>
                      {c.incident_at.split('T')[0]}{' '}
                      {c.is_out_of_policy_dates && (
                        <span className="badge badge-warn">Hors dates</span>
                      )}
                    </td>
                    <td>
                      {c.assigned_handler_id ? 'Assigné' : 'Non assigné'}
                    </td>
                    <td>
                      <Link to={`/dossiers/${c.id}`}>Détail</Link>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
              <button
                className="btn"
                disabled={page === 0}
                onClick={() => loadClaims(page - 1)}
              >
                Précédent
              </button>
              <button
                className="btn"
                disabled={!hasMore}
                onClick={() => loadClaims(page + 1)}
              >
                Suivant
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
