import React, { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../../lib/supabase';
import { useAuth } from '../auth/AuthProvider';

const NEXT_TRANSITIONS: Record<string, string[]> = {
  declare: ['en_verification'],
  en_verification: [
    'pieces_complementaires',
    'expertise',
    'decision_en_cours',
  ],
  pieces_complementaires: ['en_verification'],
  expertise: ['decision_en_cours'],
  decision_en_cours: ['accepte_simulation', 'refuse_simulation'],
  accepte_simulation: ['cloture'],
  refuse_simulation: ['cloture'],
};

// Displays the tabbed claim review workspace with optimistic concurrency.
export function ClaimDetailPage() {
  const { id } = useParams<{ id: string }>();
  const { profile, user } = useAuth();
  const isAdmin = profile?.role === 'admin';

  const [tab, setTab] = useState<
    'synthese' | 'pieces' | 'notes' | 'expertise' | 'decision'
  >('synthese');
  const [claim, setClaim] = useState<Record<string, any> | null>(null);
  const [policyDocs, setPolicyDocs] = useState<any[]>([]);
  const [attachments, setAttachments] = useState<any[]>([]);
  const [requests, setRequests] = useState<any[]>([]);
  const [history, setHistory] = useState<any[]>([]);
  const [notes, setNotes] = useState<any[]>([]);
  const [expertises, setExpertises] = useState<any[]>([]);
  const [staffList, setStaffList] = useState<any[]>([]);

  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [conflictBanner, setConflictBanner] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const [reqDocType, setReqDocType] = useState('Constat amiable');
  const [reqComment, setReqComment] = useState('');
  const [newNote, setNewNote] = useState('');
  const [expertName, setExpertName] = useState('');
  const [assessmentDate, setAssessmentDate] = useState(
    new Date().toISOString().split('T')[0],
  );
  const [findings, setFindings] = useState('');
  const [estimatedAmount, setEstimatedAmount] = useState('');
  const [decisionReason, setDecisionReason] = useState('');

  const loadAll = async () => {
    if (!supabase || !id) return;
    setLoading(true);
    setConflictBanner(null);
    setActionError(null);
    try {
      const { data: claimData } = await supabase
        .from('claims')
        .select('*')
        .eq('id', id)
        .maybeSingle();

      if (!claimData) {
        setClaim(null);
        setLoading(false);
        return;
      }

      setClaim(claimData);

      const [attRes, policyDocsRes, reqRes, histRes, notesRes, expRes] =
        await Promise.all([
          supabase
            .from('claim_attachments')
            .select('*')
            .eq('claim_id', id)
            .order('created_at', { ascending: true }),
          supabase
            .from('policy_documents')
            .select('*')
            .or(
              `policy_id.eq.${claimData.policy_id},vehicle_id.eq.${claimData.vehicle_id}`,
            )
            .order('created_at', { ascending: false }),
          supabase
            .from('claim_document_requests')
            .select('*')
            .eq('claim_id', id)
            .order('created_at', { ascending: false }),
          supabase
            .from('claim_status_history')
            .select('*')
            .eq('claim_id', id)
            .order('created_at', { ascending: true }),
          supabase
            .from('claim_internal_notes')
            .select('*')
            .eq('claim_id', id)
            .order('created_at', { ascending: false }),
          supabase
            .from('claim_expertises')
            .select('*')
            .eq('claim_id', id)
            .order('created_at', { ascending: false }),
        ]);

      setAttachments(attRes.data ?? []);
      setPolicyDocs(policyDocsRes.data ?? []);
      setRequests(reqRes.data ?? []);
      setHistory(histRes.data ?? []);
      setNotes(notesRes.data ?? []);
      setExpertises(expRes.data ?? []);

      if (isAdmin) {
        const { data: staff } = await supabase
          .from('profiles')
          .select('id, display_name, role')
          .in('role', ['gestionnaire', 'admin']);
        setStaffList(staff ?? []);
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadAll();
  }, [id, isAdmin]);

  // Generates a five-minute signed url from the target private bucket.
  const openSignedUrl = async (
    bucket: 'policy-documents' | 'claim-attachments',
    filePath: string,
  ) => {
    if (!supabase) return;
    const { data } = await supabase.storage
      .from(bucket)
      .createSignedUrl(filePath, 300);
    if (data?.signedUrl) {
      window.open(data.signedUrl, '_blank', 'noopener,noreferrer');
    }
  };

  // Updates policy document verification status and syncs policy is_verified.
  const updatePolicyDocumentStatus = async (
    documentId: string,
    policyId: string,
    nextStatus: 'verifie' | 'a_remplacer' | 'a_verifier',
  ) => {
    if (!supabase) return;
    setBusy(true);
    setActionError(null);
    try {
      const { error: docError } = await supabase
        .from('policy_documents')
        .update({ verification_status: nextStatus })
        .eq('id', documentId);
      if (docError) throw docError;

      const updatedActiveDocs = policyDocs
        .filter((d) => d.is_active && d.policy_id === policyId)
        .map((d) =>
          d.id === documentId ? { ...d, verification_status: nextStatus } : d,
        );

      const hasVerified = updatedActiveDocs.some(
        (d) => d.verification_status === 'verifie',
      );
      const hasToReplace = updatedActiveDocs.some(
        (d) => d.verification_status === 'a_remplacer',
      );

      await supabase
        .from('policies')
        .update({ is_verified: hasVerified && !hasToReplace })
        .eq('id', policyId);

      await loadAll();
    } catch (_) {
      setActionError('Impossible de mettre à jour le statut du justificatif.');
    } finally {
      setBusy(false);
    }
  };

  const handleAssign = async (handlerId: string) => {
    if (!supabase || !claim) return;
    setBusy(true);
    setActionError(null);
    try {
      const { error } = await supabase.functions.invoke('assign-claim', {
        body: { claim_id: claim.id, handler_id: handlerId || null },
      });
      if (error) throw error;
      await loadAll();
    } catch (_) {
      setActionError('Impossible de modifier l’assignation.');
    } finally {
      setBusy(false);
    }
  };

  const handleTransition = async (targetStatus: string, reason?: string) => {
    if (!supabase || !claim) return;
    setBusy(true);
    setConflictBanner(null);
    setActionError(null);

    try {
      const { error } = await supabase.functions.invoke(
        'transition-claim-status',
        {
          body: {
            claim_id: claim.id,
            expected_status: claim.status,
            target_status: targetStatus,
            reason: reason ?? decisionReason,
          },
        },
      );

      if (error) {
        const status = (error as any)?.context?.status;
        if (status === 409) {
          setConflictBanner(
            'Conflit de mise à jour : ce dossier a été modifié entre-temps par un autre utilisateur. Vos modifications n’ont pas écrasé les siennes.',
          );
          return;
        }
        throw error;
      }

      setDecisionReason('');
      await loadAll();
    } catch (_) {
      setActionError('Transition refusée ou erreur serveur.');
    } finally {
      setBusy(false);
    }
  };

  const handleAttachmentStatus = async (attId: string, status: string) => {
    if (!supabase) return;
    setBusy(true);
    await supabase
      .from('claim_attachments')
      .update({ verification_status: status })
      .eq('id', attId);
    await loadAll();
    setBusy(false);
  };

  const handleCreateRequest = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase || !claim || !user || !reqComment.trim()) return;
    setBusy(true);
    await supabase.from('claim_document_requests').insert({
      claim_id: claim.id,
      requested_by: user.id,
      document_type: reqDocType,
      comment: reqComment.trim(),
    });
    setReqComment('');
    await loadAll();
    setBusy(false);
  };

  const handleAddNote = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase || !claim || !user || !newNote.trim()) return;
    setBusy(true);
    await supabase.from('claim_internal_notes').insert({
      claim_id: claim.id,
      author_id: user.id,
      note: newNote.trim(),
    });
    setNewNote('');
    await loadAll();
    setBusy(false);
  };

  const handleAddExpertise = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase || !claim || !user || !expertName.trim() || !findings.trim()) {
      return;
    }
    setBusy(true);
    await supabase.from('claim_expertises').insert({
      claim_id: claim.id,
      created_by: user.id,
      expert_name: expertName.trim(),
      assessment_date: assessmentDate,
      findings: findings.trim(),
      estimated_amount: estimatedAmount ? Number(estimatedAmount) : null,
    });
    setExpertName('');
    setFindings('');
    setEstimatedAmount('');
    await loadAll();
    setBusy(false);
  };

  if (loading) return <p>Chargement du dossier...</p>;
  if (!claim) {
    return (
      <div className="card">
        <p>Dossier introuvable ou non assigné à votre compte.</p>
      </div>
    );
  }

  const nextStatuses = NEXT_TRANSITIONS[claim.status] ?? [];

  return (
    <div>
      <div
        className="card"
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: 12,
        }}
      >
        <div>
          <h1 style={{ margin: 0, fontSize: 22 }}>{claim.reference}</h1>
          <div style={{ display: 'flex', gap: 8, marginTop: 6 }}>
            <span className="badge">{claim.status}</span>
            <span className="badge">v{claim.version}</span>
            {claim.is_out_of_policy_dates && (
              <span className="badge badge-warn">Hors dates déclarées</span>
            )}
          </div>
        </div>

        {isAdmin && (
          <div style={{ minWidth: 240 }}>
            <label style={{ fontSize: 12 }}>
              Assigner un gestionnaire
              <select
                className="select"
                disabled={busy}
                value={claim.assigned_handler_id ?? ''}
                onChange={(e) => handleAssign(e.target.value)}
              >
                <option value="">Non assigné</option>
                {staffList.map((s) => (
                  <option key={s.id} value={s.id}>
                    {s.display_name ?? s.id.slice(0, 8)} ({s.role})
                  </option>
                ))}
              </select>
            </label>
          </div>
        )}
      </div>

      {conflictBanner && (
        <div className="card" style={{ background: 'var(--danger-bg)' }}>
          <p>{conflictBanner}</p>
          <button className="btn" onClick={loadAll}>
            Recharger le dossier
          </button>
        </div>
      )}

      {actionError && <p className="badge badge-danger">{actionError}</p>}

      <div style={{ display: 'flex', gap: 8, marginBottom: 16, flexWrap: 'wrap' }}>
        <button
          className={`btn ${tab === 'synthese' ? 'btn-primary' : ''}`}
          onClick={() => setTab('synthese')}
        >
          Synthèse & Chronologie
        </button>
        <button
          className={`btn ${tab === 'pieces' ? 'btn-primary' : ''}`}
          onClick={() => setTab('pieces')}
        >
          Contrôle pièces ({attachments.length})
        </button>
        <button
          className={`btn ${tab === 'notes' ? 'btn-primary' : ''}`}
          onClick={() => setTab('notes')}
        >
          Notes internes ({notes.length})
        </button>
        <button
          className={`btn ${tab === 'expertise' ? 'btn-primary' : ''}`}
          onClick={() => setTab('expertise')}
        >
          Expertise ({expertises.length})
        </button>
        <button
          className={`btn ${tab === 'decision' ? 'btn-primary' : ''}`}
          onClick={() => setTab('decision')}
        >
          Décision & Statut
        </button>
      </div>

      {tab === 'synthese' && (
        <div className="card">
          <h3>Récit initial (immuable)</h3>
          <p>{claim.initial_narrative}</p>
          <p>
            <strong>Lieu :</strong> {claim.location_label}
          </p>
          <h3>Chronologie</h3>
          <ul>
            {history.map((h) => (
              <li key={h.id}>
                {h.created_at.split('T')[0]} — <strong>{h.to_status}</strong> (
                {h.actor_role}) {h.reason ? `: ${h.reason}` : ''}
              </li>
            ))}
          </ul>
        </div>
      )}

      {tab === 'pieces' && (
        <div className="card">
          <h3>Justificatifs du contrat et du véhicule</h3>
          {policyDocs.filter((d) => d.is_active).length === 0 ? (
            <p>Aucun justificatif de contrat ou carte grise joint par l&apos;assuré.</p>
          ) : (
            policyDocs
              .filter((d) => d.is_active)
              .map((doc) => (
                <div
                  key={doc.id}
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    padding: '8px 0',
                    borderBottom: '1px solid var(--border)',
                    flexWrap: 'wrap',
                    gap: 8,
                  }}
                >
                  <div>
                    <strong>{doc.file_name}</strong> ({doc.document_type}) —{' '}
                    <span
                      className={`badge ${
                        doc.verification_status === 'verifie'
                          ? 'badge-success'
                          : doc.verification_status === 'a_remplacer'
                            ? 'badge-danger'
                            : 'badge-warn'
                      }`}
                    >
                      {doc.verification_status}
                    </span>
                  </div>
                  <div style={{ display: 'flex', gap: 6 }}>
                    <button
                      className="btn"
                      onClick={() =>
                        openSignedUrl('policy-documents', doc.file_path)
                      }
                    >
                      Ouvrir (5 min)
                    </button>
                    <button
                      className="btn"
                      disabled={busy}
                      onClick={() =>
                        updatePolicyDocumentStatus(
                          doc.id,
                          doc.policy_id ?? claim.policy_id,
                          'verifie',
                        )
                      }
                    >
                      Marquer vérifié
                    </button>
                    <button
                      className="btn"
                      disabled={busy}
                      onClick={() =>
                        updatePolicyDocumentStatus(
                          doc.id,
                          doc.policy_id ?? claim.policy_id,
                          'a_remplacer',
                        )
                      }
                    >
                      À remplacer
                    </button>
                  </div>
                </div>
              ))
          )}

          {policyDocs.some((d) => !d.is_active) && (
            <details style={{ marginTop: 10 }}>
              <summary>Historique des documents remplacés</summary>
              <ul>
                {policyDocs
                  .filter((d) => !d.is_active)
                  .map((doc) => (
                    <li key={doc.id}>
                      {doc.file_name} ({doc.document_type})
                    </li>
                  ))}
              </ul>
            </details>
          )}

          <h3 style={{ marginTop: 20 }}>Pièces du sinistre</h3>
          {attachments.map((att) => (
            <div
              key={att.id}
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                padding: '8px 0',
                borderBottom: '1px solid var(--border)',
              }}
            >
              <div>
                <strong>{att.file_name}</strong> ({att.attachment_type}) —{' '}
                <span className="badge">{att.verification_status}</span>
              </div>
              <div style={{ display: 'flex', gap: 6 }}>
                <button
                  className="btn"
                  onClick={() =>
                    openSignedUrl('claim-attachments', att.file_path)
                  }
                >
                  Ouvrir (5 min)
                </button>
                <button
                  className="btn"
                  disabled={busy}
                  onClick={() => handleAttachmentStatus(att.id, 'conforme')}
                >
                  Conforme
                </button>
                <button
                  className="btn"
                  disabled={busy}
                  onClick={() => handleAttachmentStatus(att.id, 'a_remplacer')}
                >
                  À remplacer
                </button>
              </div>
            </div>
          ))}

          <h3 style={{ marginTop: 20 }}>Demander une pièce complémentaire</h3>
          <form onSubmit={handleCreateRequest} style={{ display: 'grid', gap: 8 }}>
            <input
              className="input"
              value={reqDocType}
              onChange={(e) => setReqDocType(e.target.value)}
            />
            <textarea
              className="textarea"
              placeholder="Commentaire visible par l’assuré"
              value={reqComment}
              onChange={(e) => setReqComment(e.target.value)}
              required
            />
            <button className="btn btn-primary" type="submit" disabled={busy}>
              Enregistrer la demande
            </button>
          </form>
          <ul>
            {requests.map((r) => (
              <li key={r.id}>
                {r.document_type} ({r.status}) : {r.comment}
              </li>
            ))}
          </ul>
        </div>
      )}

      {tab === 'notes' && (
        <div className="card">
          <span className="badge badge-warn">Jamais visible par l&apos;assuré</span>
          <form
            onSubmit={handleAddNote}
            style={{ display: 'grid', gap: 8, marginTop: 12 }}
          >
            <textarea
              className="textarea"
              placeholder="Observation interne confidentielle"
              value={newNote}
              onChange={(e) => setNewNote(e.target.value)}
              required
            />
            <button className="btn btn-primary" type="submit" disabled={busy}>
              Ajouter la note
            </button>
          </form>
          <ul>
            {notes.map((n) => (
              <li key={n.id}>
                {n.created_at.split('T')[0]} : {n.note}
              </li>
            ))}
          </ul>
        </div>
      )}

      {tab === 'expertise' && (
        <div className="card">
          <h3>Nouveau rapport d&apos;expertise</h3>
          <form
            onSubmit={handleAddExpertise}
            style={{ display: 'grid', gap: 8 }}
          >
            <input
              className="input"
              placeholder="Nom de l’expert"
              value={expertName}
              onChange={(e) => setExpertName(e.target.value)}
              required
            />
            <input
              className="input"
              type="date"
              value={assessmentDate}
              onChange={(e) => setAssessmentDate(e.target.value)}
              required
            />
            <textarea
              className="textarea"
              placeholder="Conclusions / constatations"
              value={findings}
              onChange={(e) => setFindings(e.target.value)}
              required
            />
            <input
              className="input"
              type="number"
              placeholder="Estimation indicative (MAD — simulation)"
              value={estimatedAmount}
              onChange={(e) => setEstimatedAmount(e.target.value)}
            />
            <button className="btn btn-primary" type="submit" disabled={busy}>
              Enregistrer l&apos;expertise
            </button>
          </form>
          <ul>
            {expertises.map((ex) => (
              <li key={ex.id}>
                {ex.assessment_date} — <strong>{ex.expert_name}</strong> :{' '}
                {ex.findings}
              </li>
            ))}
          </ul>
        </div>
      )}

      {tab === 'decision' && (
        <div className="card">
          <p className="badge badge-warn">
            Simulation pédagogique uniquement — ne déclenche aucun virement ni
            engagement contractuel.
          </p>
          <div style={{ display: 'grid', gap: 10, marginTop: 12 }}>
            <textarea
              className="textarea"
              placeholder="Motif (obligatoire pour acceptation ou refus simulé)"
              value={decisionReason}
              onChange={(e) => setDecisionReason(e.target.value)}
            />
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              {nextStatuses.map((target) => (
                <button
                  key={target}
                  className="btn btn-primary"
                  disabled={busy}
                  onClick={() => handleTransition(target)}
                >
                  Passer à : {target}
                </button>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
