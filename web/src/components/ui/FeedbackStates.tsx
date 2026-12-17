// Renders an empty state card with a french message.
export function EmptyState({ message }: { message: string }) {
  return (
    <div
      className="card"
      style={{ textAlign: 'center', color: 'var(--color-text-muted)' }}
    >
      <p style={{ margin: 0 }}>{message}</p>
    </div>
  );
}

// Renders an error alert card with an optional retry button.
export function ErrorAlert({
  message,
  onRetry,
}: {
  message: string;
  onRetry?: () => void;
}) {
  return (
    <div className="card" style={{ background: 'var(--color-danger-bg)' }}>
      <p style={{ marginTop: 0, color: 'var(--color-danger)' }}>{message}</p>
      {onRetry && (
        <button className="btn" onClick={onRetry}>
          Réessayer
        </button>
      )}
    </div>
  );
}

// Renders a lightweight loading placeholder card.
export function LoadingSkeleton({ label = 'Chargement...' }: { label?: string }) {
  return (
    <div className="card" style={{ color: 'var(--color-text-muted)' }}>
      {label}
    </div>
  );
}
