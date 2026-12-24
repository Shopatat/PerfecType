#!/usr/bin/env bash
# Essai de l'APK sur un Android virtuel (workflow « Appli Android », job « essai ») :
# installation, ouverture de l'appli, clavier PerfecType dans un champ, écoute, Demande, mode sombre.
# Les captures sortent dans le journal du job (lignes « CAPTURE nom base64 », petites, pour les regarder),
# et le job échoue si l'appli ou le clavier plante.
set -u
APK="$1"
PKG=fr.shopatat.perfectype
ICI="$(cd "$(dirname "$0")" && pwd)"

# L'Android virtuel a disparu : inutile d'attendre, on montre ce qu'on a
vivant() {
  if ! timeout 10 adb shell true 2>/dev/null; then
    echo "::error::L'Android virtuel ne répond plus (étape : $1)"
    echo "=== Derniers messages d'Android ==="
    tail -120 /tmp/logcat.txt
    exit 1
  fi
}
capture() {
  vivant "$1"
  timeout 20 adb exec-out screencap -p > "/tmp/$1.png"
  python3 "$ICI/capture.py" "/tmp/$1.png" "$1"
}

# Plantage de l'appli ou du clavier : on dit après quelle étape
plantage() {
  if timeout 20 adb logcat -d -b crash | grep -q "$PKG"; then
    echo "::error::Plantage de PerfecType (étape : $1)"
    timeout 20 adb logcat -d -b crash | tail -60
    exit 1
  fi
}
# La vague doit remplir le clavier : sinon l'écoute ne s'est pas ouverte
ecoute() {
  if ! python3 "$ICI/capture.py" "/tmp/$1.png" --voile; then echo "::error::L'écoute ne s'est pas ouverte (étape : $1)"; exit 1; fi
}

# Laisser les services de Google finir de démarrer (sinon Android peut tuer l'appli juste après son ouverture)
sleep 30
adb logcat -c
adb logcat -v time > /tmp/logcat.txt 2>/dev/null &
adb install -r "$APK" || exit 1
adb shell pm grant $PKG android.permission.RECORD_AUDIO
adb shell am start -W -n $PKG/.MainActivity
sleep 15
# Il arrive que l'appli disparaisse pendant que l'Android virtuel finit de s'installer : on note pourquoi, et on la rouvre une seule fois
devant() { timeout 20 adb shell dumpsys activity activities | grep -E 'ResumedActivity' | grep -q "$PKG"; }
if ! devant; then
  capture 1-appli-disparue
  plantage 1-appli
  echo "PerfecType n'est plus devant 15 s après son ouverture. Ce qu'en dit Android :"
  grep -aE "ActivityManager|ActivityTaskManager|lmkd|Zygote" /tmp/logcat.txt | grep -aE "$PKG|webview|Killing|died" | cut -c1-220 | tail -25
  adb shell am start -W -n $PKG/.MainActivity
  sleep 15
  if ! devant; then echo "::error::PerfecType ne reste pas ouvert"; exit 1; fi
fi
capture 1-appli
# Passer l'accueil, puis Réglages (onglet de droite) pour voir la carte Clavier
adb shell input tap 210 2178
sleep 2
capture 1b-dicter
adb shell input tap 990 2280
sleep 2
adb shell input swipe 540 1600 540 700 300
sleep 2
capture 1c-reglages

# Le clavier PerfecType, dans la fiche « Nouveau contact » (un champ texte toujours présent)
# Un Android virtuel lent met parfois plus de 30 s à enregistrer un clavier tout juste installé (« Unknown input method »)
for i in $(seq 1 20); do adb shell ime list -a -s | grep -q "$PKG" && break; sleep 3; done
adb shell ime enable $PKG/.ClavierService
adb shell ime set $PKG/.ClavierService
adb shell input keyevent KEYCODE_HOME
adb shell am start -a android.intent.action.INSERT -t vnd.android.cursor.dir/contact
sleep 6
adb shell input tap 540 880   # champ « Prénom »
sleep 3
capture 2-clavier
read -r X Y < <(python3 "$ICI/capture.py" /tmp/2-clavier.png --micro)
if [ "$X" = "0" ]; then adb shell input tap 540 880; sleep 3; capture 2-clavier; read -r X Y < <(python3 "$ICI/capture.py" /tmp/2-clavier.png --micro); fi
echo "Micro trouvé en $X,$Y"
if [ "$X" = "0" ]; then echo "::error::Clavier PerfecType introuvable à l'écran"; exit 1; fi

# Dicter : appui simple, écoute 3 s, appui n'importe où pour arrêter
adb shell input tap "$X" "$Y"
sleep 3
capture 3-ecoute
plantage 3-ecoute
ecoute 3-ecoute
adb shell input tap "$X" "$Y"
sleep 1
capture 4-travail
sleep 8
capture 5-apres
plantage 5-apres

# Dicter à la suite d'un texte déjà écrit (plantage de la 1.53 à la 1.55 : l'essai ne dictait que dans un champ vide)
adb shell input text 'Coucou%sMarie,%son%sse%svoit%sdemain%sParis'
sleep 2
adb shell input tap "$X" "$Y"
sleep 3
capture 5b-ecoute-texte
plantage 5b-ecoute-texte
ecoute 5b-ecoute-texte
adb shell input tap "$X" "$Y"
sleep 8

# ⌫ maintenu : tout s'efface d'un coup, puis ↶ (entre le globe et le micro) rend le texte
# (un Android virtuel lent perd parfois la fin du texte tapé par adb : on compare à ce qui était vraiment dans le champ)
champ() { timeout 30 adb exec-out uiautomator dump /dev/tty 2>/dev/null | grep -o 'text="Coucou Marie[^"]*"' | head -1; }
read -r LARGEUR DENSITE < <(echo "$(adb shell wm size | tail -1 | sed 's/.*: //;s/x.*//') $(adb shell wm density | tail -1 | sed 's/.*: //')" | tr -d '\r')
dp() { echo $(($1 * DENSITE / 160)); }
AVANT=$(champ)
if [ -z "$AVANT" ]; then echo "::error::Le texte tapé n'est pas dans le champ avant l'essai de ⌫"; exit 1; fi
EFF=$((LARGEUR - $(dp 46)))
adb shell input swipe $EFF "$Y" $EFF "$Y" 1900
sleep 2
capture 5c-tout-efface
plantage 5c-tout-efface
if [ -n "$(champ)" ]; then echo "::error::⌫ maintenu n'a pas tout effacé"; exit 1; fi
adb shell input tap $(((LARGEUR / 2 + $(dp 28)) / 2)) "$Y"
sleep 2
capture 5d-annule
plantage 5d-annule
APRES=$(champ)
if [ "$APRES" != "$AVANT" ]; then echo "::error::↶ n'a pas rendu tout le texte (avant : $AVANT, après : $APRES)"; exit 1; fi
echo "⌫ maintenu puis ↶ : OK ($APRES)"

# Demande : appui maintenu
adb shell input swipe "$X" "$Y" "$X" "$Y" 1300
sleep 3
capture 6-demande
plantage 6-demande
ecoute 6-demande

# Mode sombre pendant l'écoute : Android reconstruit le clavier (et l'appli Contacts, qui peut fermer son champ :
# l'écoute s'arrête alors, c'est normal). Rien ne doit planter.
adb shell cmd uimode night yes
sleep 4
capture 6b-demande-sombre
plantage 6b-demande-sombre
if python3 "$ICI/capture.py" /tmp/6b-demande-sombre.png --voile; then adb shell input tap "$X" "$Y"; fi
sleep 8

# Mode sombre
adb shell cmd uimode night yes
sleep 4
capture 7-sombre
adb shell input keyevent KEYCODE_HOME
adb shell am start -W -n $PKG/.MainActivity
sleep 8
capture 8-appli-sombre

echo "=== Journal de l'appli ==="
timeout 20 adb logcat -d | grep -E "fr.shopatat.perfectype|AndroidRuntime|chromium.*Console" | tail -80
plantage "fin de l'essai"
echo "Aucun plantage."
