import 'dart:math' as math;

/// Mesures du corps : IMC, % de graisse estimé, calories par jour, poids
/// conseillé. Formules publiques, sans balance à impédance.
enum Sex { homme, femme }

Sex? sexFrom(Object? v) => switch (v) {
      'H' || 'homme' => Sex.homme,
      'F' || 'femme' => Sex.femme,
      _ => null,
    };

String sexCode(Sex s) => s == Sex.homme ? 'H' : 'F';

/// Un poids daté (historique).
class WeightPoint {
  final DateTime date;
  final double kg;
  const WeightPoint(this.date, this.kg);
}

/// IMC = poids ÷ taille² (m).
double bmi(double kg, int heightCm) {
  final m = heightCm / 100;
  return kg / (m * m);
}

String bmiCategory(double b) => b < 18.5
    ? 'Insuffisance pondérale'
    : b < 25
        ? 'Corpulence normale'
        : b < 30
            ? 'Surpoids'
            : 'Obésité';

/// % de graisse estimé (Deurenberg 1991) : 1,2 × IMC + 0,23 × âge
/// − 10,8 × (homme = 1) − 5,4. Estimation (±4 %), pas une mesure.
double bodyFatPct(double bmiValue, int age, Sex sex) =>
    1.2 * bmiValue + 0.23 * age - 10.8 * (sex == Sex.homme ? 1 : 0) - 5.4;

/// Métabolisme de base (Mifflin-St Jeor), kcal/jour.
double bmr(double kg, int heightCm, int age, Sex sex) =>
    10 * kg + 6.25 * heightCm - 5 * age + (sex == Sex.homme ? 5 : -161);

/// Niveau d'activité et son facteur (besoins = métabolisme × facteur).
enum Activity {
  sedentaire('Sédentaire', 1.2),
  leger('Léger', 1.375),
  modere('Modéré', 1.55),
  actif('Actif', 1.725),
  tresActif('Très actif', 1.9);

  final String label;
  final double factor;
  const Activity(this.label, this.factor);
}

Activity? activityFrom(Object? v) {
  for (final a in Activity.values) {
    if (a.name == v) return a;
  }
  return null;
}

/// Activité d'après le nombre de jours d'entraînement des 4 dernières
/// semaines : < 1/sem. sédentaire, 1–2 léger, 3–4 modéré, 5–6 actif, 7
/// très actif.
Activity activityFromSessions(Iterable<DateTime> sessionDays, DateTime now) {
  final from = DateTime(now.year, now.month, now.day - 27);
  final days = {
    for (final d in sessionDays)
      if (!DateTime(d.year, d.month, d.day).isBefore(from))
        DateTime(d.year, d.month, d.day)
  };
  final perWeek = days.length / 4;
  if (perWeek < 1) return Activity.sedentaire;
  if (perWeek < 3) return Activity.leger;
  if (perWeek < 5) return Activity.modere;
  if (perWeek < 7) return Activity.actif;
  return Activity.tresActif;
}

/// Fourchette de poids pour un IMC « normal » (18,5 – 25).
(double, double) normalWeightRange(int heightCm) {
  final m = heightCm / 100;
  return (18.5 * m * m, 25 * m * m);
}

/// Poids conseillé : formule de Lorentz (taille, sexe), ramenée dans la
/// fourchette IMC normal si elle en sort.
double advisedWeight(int heightCm, Sex sex) {
  final lorentz =
      heightCm - 100 - (heightCm - 150) / (sex == Sex.homme ? 4 : 2.5);
  final (lo, hi) = normalWeightRange(heightCm);
  return math.min(hi, math.max(lo, lorentz));
}

int ageFrom(int birthYear, DateTime now) => now.year - birthYear;
