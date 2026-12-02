# Récupère les rapports de plantage envoyés depuis TestFlight (bouton « Partager » après un plantage).
# Lancé par .github/workflows/plantages.yml. N'affiche ni nom ni adresse du testeur : le journal du dépôt est public.
import json, os, sys, time, urllib.request, urllib.parse
import jwt  # PyJWT

cle = open(os.environ["CLE_P8"]).read()
jeton = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                   cle, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def api(chemin, **params):
    url = "https://api.appstoreconnect.apple.com" + chemin + ("?" + urllib.parse.urlencode(params) if params else "")
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + jeton})
    try:
        with urllib.request.urlopen(req) as r: return json.load(r)
    except urllib.error.HTTPError as e:
        print(f"::warning::{chemin} → {e.code} {e.read().decode()[:400]}"); return None

app = api("/v1/apps", **{"filter[bundleId]": "fr.shopatat.perfectype"})
if not app or not app["data"]: sys.exit("Appli introuvable")
app_id = app["data"][0]["id"]
nb = int(os.environ.get("NOMBRE", "5"))
r = api(f"/v1/apps/{app_id}/betaFeedbackCrashSubmissions", limit=50) or {"data": []}
r["data"] = sorted(r["data"], key=lambda s: s["attributes"].get("createdDate") or "", reverse=True)[:nb]
print(f"{len(r['data'])} rapport(s) de plantage partagé(s)\n")
os.makedirs("plantages", exist_ok=True)
for s in r["data"]:
    a = s["attributes"]
    entete = f"=== {a.get('createdDate')} · {a.get('deviceModel')} · iOS {a.get('osVersion')} · {a.get('appPlatform') or ''} · batterie {a.get('batteryPercentage')} %"
    print(entete)
    log = api(f"/v1/betaFeedbackCrashSubmissions/{s['id']}/crashLog")
    texte = (log or {}).get("data", {}).get("attributes", {}).get("logText") or "(journal pas encore disponible)"
    open(f"plantages/{s['id']}.txt", "w").write(entete + "\n" + texte)
    # Les lignes utiles : en-tête, raison, et le fil qui a planté
    lignes = texte.splitlines()
    print("\n".join(lignes[:400]))
    print("\n")
