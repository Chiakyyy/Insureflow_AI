import React from 'react';

interface KpiStatCardProps {
  label: string;
  value: number | string;
  caption?: string;
  icon?: React.ReactNode;
  onClick?: () => void;
}

// Displays an executive metric card with tabular numerals.
export function KpiStatCard({
  label,
  value,
  caption,
  icon,
  onClick,
}: KpiStatCardProps) {
  return (
    <div
      className="card"
      onClick={onClick}
      style={{
        marginBottom: 0,
        cursor: onClick ? 'pointer' : 'default',
      }}
    >
      <div
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          color: 'var(--color-text-muted)',
          fontSize: 12,
          fontWeight: 600,
        }}
      >
        <span>{label}</span>
        {icon}
      </div>
      <div style={{ fontSize: 28, fontWeight: 700, marginTop: 6 }}>{value}</div>
      {caption && (
        <div
          style={{
            fontSize: 12,
            color: 'var(--color-text-muted)',
            marginTop: 4,
          }}
        >
          {caption}
        </div>
      )}
    </div>
  );
}
