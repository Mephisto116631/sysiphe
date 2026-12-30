import 'package:flutter/foundation.dart';

/// Incrémenté quand des données partagées changent en masse (recalcul des
/// efforts, nouveaux coefficients). Les onglets gardés en mémoire
/// (IndexedStack) l'écoutent pour se recharger.
final dataVersion = ValueNotifier<int>(0);

/// Exercice demandé depuis l'onglet Groupes musculaires : Accueil bascule sur Saisie, qui
/// ouvre sa carte (ou la fiche « Nouvel exercice » pré-remplie), puis remet
/// la valeur à null.
final pendingExercise = ValueNotifier<String?>(null);

/// Incrémenté quand les groupes musculaires d'un exercice changent.
final muscleGroupsVersion = ValueNotifier<int>(0);

void notifyDataChanged() => dataVersion.value++;
