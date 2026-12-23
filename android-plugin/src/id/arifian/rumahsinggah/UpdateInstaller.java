package id.arifian.rumahsinggah;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import java.io.File;
import java.security.MessageDigest;

/** Opens Android's own confirmation UI. Never installs silently or bypasses permission. */
public final class UpdateInstaller extends GodotPlugin {
    public UpdateInstaller(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "RumahUpdateInstaller"; }
    /** Called by scripts/haptics.gd. Zero strength or duration stops the motors. */
    @UsedByGodot public int vibrateController(float weak, float strong, int milliseconds) {
        return ControllerRumble.play(weak, strong, milliseconds);
    }
    /** Load, memory and heat for the performance meter. */
    @UsedByGodot public String deviceStats() {
        Activity activity = getActivity();
        return activity == null ? "" : DeviceStats.read(activity.getApplicationContext());
    }
    /** Plain-language answer for the settings screen: what Android offers for each pad. */
    @UsedByGodot public String describeControllers() { return ControllerRumble.describe(); }
    @SuppressWarnings("deprecation")
    private Signature[] signatures(PackageInfo info) {
        if (Build.VERSION.SDK_INT >= 28) return info.signingInfo.getApkContentsSigners();
        return info.signatures;
    }
    @UsedByGodot public int installUpdate(String absolutePath) {
        Activity activity = getActivity();
        if (activity == null) return -1;
        try {
            File source = new File(absolutePath).getCanonicalFile();
            File files = activity.getFilesDir().getCanonicalFile();
            if (!source.getPath().startsWith(files.getPath() + File.separator)
                    || !source.isFile() || !source.getName().endsWith(".apk")) return -2;
            PackageManager pm = activity.getPackageManager();
            int flags = Build.VERSION.SDK_INT >= 28 ? PackageManager.GET_SIGNING_CERTIFICATES : PackageManager.GET_SIGNATURES;
            PackageInfo incoming = pm.getPackageArchiveInfo(source.getPath(), flags);
            PackageInfo installed = pm.getPackageInfo(activity.getPackageName(), flags);
            if (incoming == null || !activity.getPackageName().equals(incoming.packageName)) return -3;
            long incomingVersion = Build.VERSION.SDK_INT >= 28 ? incoming.getLongVersionCode() : incoming.versionCode;
            long installedVersion = Build.VERSION.SDK_INT >= 28 ? installed.getLongVersionCode() : installed.versionCode;
            if (incomingVersion <= installedVersion) return -4;
            Signature[] newSignatures = signatures(incoming);
            Signature[] oldSignatures = signatures(installed);
            if (newSignatures == null || oldSignatures == null || newSignatures.length != 1 || oldSignatures.length != 1
                    || !MessageDigest.isEqual(newSignatures[0].toByteArray(), oldSignatures[0].toByteArray())) return -5;
            if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
                activity.runOnUiThread(() -> activity.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + activity.getPackageName()))));
                return 1;
            }
            File directory = new File(activity.getCacheDir(), "updates");
            if (!directory.isDirectory() && !directory.mkdirs()) return -6;
            File destination = new File(directory, "update.apk");
            // Keep API 24/25 compatibility; java.nio.file starts at API 26.
            try (java.io.InputStream input = new java.io.FileInputStream(source);
                 java.io.OutputStream output = new java.io.FileOutputStream(destination)) {
                byte[] buffer = new byte[65536];
                int count;
                while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            }
            Uri uri = Uri.parse("content://" + activity.getPackageName() + ".updates/update.apk");
            Intent intent = new Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
            activity.runOnUiThread(() -> activity.startActivity(intent));
            return 0;
        } catch (Exception error) { return -7; }
    }
}
