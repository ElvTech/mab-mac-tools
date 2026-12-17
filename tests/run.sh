#!/usr/bin/env bash
# Tests de mab-import.sh : ./tests/run.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
S="bash ./mab-import.sh"
ok=0; ko=0
check() { # nom attendu obtenu
  if [[ "$2" == "$3" ]]; then ok=$((ok + 1)); echo "  ✓ $1"
  else ko=$((ko + 1)); echo "  ✗ $1"; echo "    attendu : $2"; echo "    obtenu  : $3"; fi
}

echo "Formats d'entrée"
for m in "00:00:5e:00:53:2a" "00-00-5E-00-53-2A" "0000.5e00.532a" "00005E00532A" " 00:00:5e:00:53:2a "; do
  check "« $m »" "00005e00532a" "$(printf '%s\n' "$m" | $S -f liste - 2>/dev/null)"
done

echo "Styles de sortie"
check "deux-points" "00:00:5e:00:53:2a" "$(echo 00005e00532a | $S -f liste -s deux-points - 2>/dev/null)"
check "tirets" "00-00-5E-00-53-2A" "$(echo 00005e00532a | $S -f liste -s tirets - 2>/dev/null)"

echo "Contrôles"
check "format invalide rejeté" "" "$(echo 00:00:5e:00:53 | $S -f liste - 2>/dev/null)"
check "multicast rejetée" "" "$(echo 01:00:5e:00:00:fb | $S -f liste - 2>/dev/null)"
check "broadcast rejetée" "" "$(echo ff:ff:ff:ff:ff:ff | $S -f liste - 2>/dev/null)"
check "doublon ignoré" "00005e005301" "$(printf '00:00:5e:00:53:01\n00-00-5E-00-53-01\n' | $S -f liste - 2>/dev/null)"
check "MAC locale signalée" "1" "$(echo 02:00:5e:10:20:30 | $S -f liste - 2>&1 >/dev/null | grep -c 'adresse locale')"
check "commentaires et lignes vides ignorés" "00005e005301" "$(printf '# test\n\n00:00:5e:00:53:01\n' | $S -f liste - 2>/dev/null)"
check "fin de ligne Windows (CRLF)" "00005e005301" "$(printf '00:00:5e:00:53:01\r\n' | $S -f liste - 2>/dev/null)"

echo "Sorties"
check "entrée FreeRADIUS" '00005e005301	Cleartext-Password := "00005e005301"' "$(echo 00:00:5e:00:53:01 | $S - 2>/dev/null | tail -n 1)"
check "libellé en commentaire" "# Imprimante" "$(echo '00:00:5e:00:53:01;Imprimante' | $S - 2>/dev/null | sed -n 2p)"
check "CSV avec libellé" '00:00:5e:00:53:01,"Imprimante"' "$(echo '00:00:5e:00:53:01,Imprimante' | $S -f csv -s deux-points - 2>/dev/null | tail -n 1)"
check "guillemets retirés du libellé" '00005e005301,"Bureau A"' "$(echo '00:00:5e:00:53:01;"Bureau A"' | $S -f csv - 2>/dev/null | tail -n 1)"

echo "Codes de sortie"
echo zz | $S -S - >/dev/null 2>&1; check "-S avec rejet -> 2" "2" "$?"
echo 00:00:5e:00:53:01 | $S -S - >/dev/null 2>&1; check "-S sans rejet -> 0" "0" "$?"
$S -f inconnu - </dev/null >/dev/null 2>&1; check "format inconnu -> 1" "1" "$?"

echo "Exemple fourni"
check "bilan de l'exemple" "bilan : 5 acceptée(s), 2 rejetée(s), 1 doublon(s), 1 à vérifier" "$($S exemples/equipements.csv 2>&1 >/dev/null | tail -n 1)"

echo
echo "$ok réussi(s), $ko échoué(s)"
[[ $ko -eq 0 ]]
