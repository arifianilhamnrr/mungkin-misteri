package id.arifian.rumahsinggah;

import android.app.ActivityManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.Build;
import android.os.PowerManager;
import android.os.Process;
import android.os.SystemClock;
import java.util.Locale;

/** What Android lets an app read about its own load. Needs no permission. */
final class DeviceStats {
    private static final String[] HEAT = {"normal", "hangat", "panas", "sangat panas", "kritis", "darurat", "mati"};
    private static long lastCpu;
    private static long lastTime;

    private DeviceStats() {}

    /** The game's own processor use; Android hides the load of the whole device. */
    private static int processorPercent() {
        long cpu = Process.getElapsedCpuTime();
        long now = SystemClock.elapsedRealtime();
        long span = now - lastTime;
        int cores = Math.max(1, Runtime.getRuntime().availableProcessors());
        int percent = lastTime == 0 || span <= 0 ? 0 : (int) Math.round(100.0 * (cpu - lastCpu) / span / cores);
        lastCpu = cpu;
        lastTime = now;
        return Math.max(0, Math.min(100, percent));
    }

    static String read(Context context) {
        StringBuilder text = new StringBuilder();
        try {
            text.append(String.format(Locale.ROOT, "Beban CPU game %d%% dari %d inti", processorPercent(), Runtime.getRuntime().availableProcessors()));
            ActivityManager manager = (ActivityManager) context.getSystemService(Context.ACTIVITY_SERVICE);
            ActivityManager.MemoryInfo memory = new ActivityManager.MemoryInfo();
            manager.getMemoryInfo(memory);
            text.append(String.format(Locale.ROOT, "\nMemori game %d MB   RAM tab %.1f dari %.1f GB", android.os.Debug.getNativeHeapAllocatedSize() / 1048576, (memory.totalMem - memory.availMem) / 1e9, memory.totalMem / 1e9));
            Intent battery = context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
            if (battery != null) {
                text.append(String.format(Locale.ROOT, "\nBaterai %.1f°C", battery.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0));
            }
            if (Build.VERSION.SDK_INT >= 29) {
                PowerManager power = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
                int status = power.getCurrentThermalStatus();
                if (status >= 0 && status < HEAT.length) text.append("   suhu ").append(HEAT[status]);
            }
        } catch (RuntimeException ignored) {
            // A reading that some vendor blocks is simply left out.
        }
        return text.toString();
    }
}
