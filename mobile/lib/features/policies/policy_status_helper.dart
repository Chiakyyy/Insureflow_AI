// Enumerates the date-driven validity states for a declared policy.
enum PolicyExpiryState { expired, expiringSoon, active }

// Holds computed expiry status, badge text, and warning copy.
class PolicyExpiryInfo {
  const PolicyExpiryInfo({
    required this.state,
    required this.badgeLabel,
    required this.daysRemaining,
    this.warningBanner,
  });

  final PolicyExpiryState state;
  final String badgeLabel;
  final int daysRemaining;
  final String? warningBanner;
}

// Evaluates policy expiry state from declared start and end dates.
PolicyExpiryInfo evaluatePolicyExpiry({
  required DateTime startDate,
  required DateTime endDate,
  DateTime? referenceDate,
  int expiryWarningDays = 30,
}) {
  final now = referenceDate ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final normalizedEnd = DateTime(endDate.year, endDate.month, endDate.day);
  final daysRemaining = normalizedEnd.difference(today).inDays;

  if (daysRemaining < 0) {
    return PolicyExpiryInfo(
      state: PolicyExpiryState.expired,
      badgeLabel: 'Expiré',
      daysRemaining: daysRemaining,
      warningBanner:
          'Contrat expiré — couverture non active selon les dates déclarées.',
    );
  }

  if (daysRemaining <= expiryWarningDays) {
    return PolicyExpiryInfo(
      state: PolicyExpiryState.expiringSoon,
      badgeLabel: 'Expire bientôt (dans $daysRemaining jours)',
      daysRemaining: daysRemaining,
      warningBanner:
          'Ce contrat arrive à échéance dans $daysRemaining jours selon les dates déclarées.',
    );
  }

  return PolicyExpiryInfo(
    state: PolicyExpiryState.active,
    badgeLabel: 'En cours (dates déclarées)',
    daysRemaining: daysRemaining,
  );
}
