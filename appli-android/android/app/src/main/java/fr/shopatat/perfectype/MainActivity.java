package fr.shopatat.perfectype;

import android.os.Bundle;

import androidx.activity.OnBackPressedCallback;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    /** Actif seulement quand la page a quelque chose à fermer : à l'accueil, Android garde son geste et son animation. */
    private final OnBackPressedCallback retour = new OnBackPressedCallback(false) {
        @Override public void handleOnBackPressed() { getBridge().triggerWindowJSEvent("retourAndroid"); }
    };

    void retourPourLaPage(boolean actif) { retour.setEnabled(actif); }

    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(ClavierPlugin.class); // avant super.onCreate, comme le veut Capacitor
        super.onCreate(savedInstanceState);
        getOnBackPressedDispatcher().addCallback(this, retour);
    }

    @Override
    public void onResume() {
        super.onResume();
        Maj.verifier(this); // nouvelle version sur GitHub ? (au plus toutes les 6 h)
    }
}
