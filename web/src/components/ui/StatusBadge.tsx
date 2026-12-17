// Renders a semantic status pill for claim and document states.
export function StatusBadge({ status }: { status: string }) {
  const toneClass = (() => {
    switch (status) {
      case 'verifie':
      case 'conforme':
      case 'accepte_simulation':
        return 'badge-success';
      case 'pieces_complementaires':
      case 'a_verifier':
      case 'expertise':
        return 'badge-warn';
      case 'a_remplacer':
      case 'refuse_simulation':
        return 'badge-danger';
      case 'declare':
      case 'en_verification':
      case 'decision_en_cours':
        return 'badge-info';
      default:
        return '';
    }
  })();

  return <span className={`badge ${toneClass}`}>{status}</span>;
}
