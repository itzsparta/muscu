package fr.remi.muscu

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // Retour dans l'app : Android peut garder la hauteur d'un clavier fermé entre-temps (rectangle noir).
    // On redemande les marges système pour que Flutter reçoive la vraie valeur.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) window.decorView.requestApplyInsets()
    }
}
