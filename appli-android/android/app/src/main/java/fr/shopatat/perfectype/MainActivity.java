package fr.shopatat.perfectype;

import android.os.Bundle;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(ClavierPlugin.class); // avant super.onCreate, comme le veut Capacitor
        super.onCreate(savedInstanceState);
    }

    @Override
    public void onResume() {
        super.onResume();
        Maj.verifier(this); // nouvelle version sur GitHub ? (au plus toutes les 6 h)
    }
}
