package VOLERY_PACKAGE;

import android.util.Base64;
import android.util.Log;
import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Iterator;
import org.json.JSONObject;

// tools/platform.vsh substitutes the application's package name.
public class VoleryActivity extends org.libsdl.app.SDLActivity {
    @Override
    protected String[] getArguments() {
        // adb run-as writes this into the debug app's private files directory.
        // Never take environment overrides from this exported Activity's Intent.
        File launchEnv = new File(getFilesDir(), ".volery-env");
        if (!launchEnv.isFile()) return new String[0];
        ArrayList<String> args = new ArrayList<>();
        try {
            byte[] bytes = Base64.decode(Files.readAllBytes(launchEnv.toPath()), Base64.DEFAULT);
            JSONObject env = new JSONObject(new String(bytes, StandardCharsets.UTF_8));
            Iterator<String> keys = env.keys();
            while (keys.hasNext()) {
                String key = keys.next();
                if (key.matches("[A-Za-z_][A-Za-z0-9_]*")) {
                    args.add("--volery-env=" + key + "=" + env.getString(key));
                }
            }
        } catch (Exception err) {
            Log.w("volery", "Could not read the launch environment");
        } finally {
            launchEnv.delete();
        }
        return args.toArray(new String[0]);
    }
}
