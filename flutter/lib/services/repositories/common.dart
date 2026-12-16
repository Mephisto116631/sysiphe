/// Délai maximal d'une requête : au-delà, on passe en mode hors ligne.
const kRequestTimeout = Duration(seconds: 12);

/// Supabase plafonne chaque réponse à 1 000 lignes : on pagine.
const kPageSize = 1000;
