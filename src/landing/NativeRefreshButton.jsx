// Both readings are independent. Keep the visible action near its evidence.
export default function NativeRefreshButton({ label, loading, disabled, onClick }) {
  return <button className="bn-circle" onClick={onClick} disabled={disabled || loading} aria-label={label} aria-busy={loading} title={label}>
    <svg width="16" height="16" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" fill="none" aria-hidden="true">
      <path d="M13 1l4 4-4 4M17 5h-5a8 8 0 1 0 8 8" />
    </svg>
  </button>
}
