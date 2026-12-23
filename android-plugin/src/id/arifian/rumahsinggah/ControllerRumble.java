package id.arifian.rumahsinggah;

import android.os.Build;
import android.os.CombinedVibration;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.view.InputDevice;

/** Rumble for USB and Bluetooth gamepads; Godot's Android port does not provide it. */
final class ControllerRumble {
    private ControllerRumble() {}

    private static boolean isGamepad(InputDevice device) {
        if (device == null || device.isVirtual()) return false;
        int sources = device.getSources();
        return (sources & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
                || (sources & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK;
    }

    private static int amplitude(float strength) {
        return Math.max(1, Math.min(255, Math.round(strength * 255f)));
    }

    /** Returns how many gamepads accepted the request. */
    static int play(float weak, float strong, int milliseconds) {
        int reached = 0;
        boolean stop = milliseconds <= 0 || (weak <= 0f && strong <= 0f);
        for (int id : InputDevice.getDeviceIds()) {
            InputDevice device = InputDevice.getDevice(id);
            if (!isGamepad(device)) continue;
            try {
                if (Build.VERSION.SDK_INT >= 31) {
                    if (dualMotor(device.getVibratorManager(), weak, strong, milliseconds, stop)) reached++;
                } else if (single(device, Math.max(weak, strong), milliseconds, stop)) {
                    reached++;
                }
            } catch (RuntimeException ignored) {
                // A pad that disconnects mid-pulse must never take the game down.
            }
        }
        return reached;
    }

    private static boolean dualMotor(VibratorManager manager, float weak, float strong, int milliseconds, boolean stop) {
        int[] motors = manager.getVibratorIds();
        if (motors.length == 0) return false;
        if (stop) { manager.cancel(); return true; }
        CombinedVibration.ParallelCombination mix = CombinedVibration.startParallel();
        boolean any = false;
        for (int i = 0; i < motors.length; i++) {
            // Android lists the heavy, low-frequency motor first.
            float strength = motors.length == 1 ? Math.max(weak, strong) : (i == 0 ? strong : weak);
            if (strength <= 0f) continue;
            Vibrator motor = manager.getVibrator(motors[i]);
            int level = motor.hasAmplitudeControl() ? amplitude(strength) : VibrationEffect.DEFAULT_AMPLITUDE;
            mix.addVibrator(motors[i], VibrationEffect.createOneShot(milliseconds, level));
            any = true;
        }
        if (any) manager.vibrate(mix.combine());
        return any;
    }

    @SuppressWarnings("deprecation")
    private static boolean single(InputDevice device, float strength, int milliseconds, boolean stop) {
        Vibrator motor = device.getVibrator();
        if (motor == null || !motor.hasVibrator()) return false;
        if (stop) { motor.cancel(); return true; }
        if (Build.VERSION.SDK_INT >= 26) {
            int level = motor.hasAmplitudeControl() ? amplitude(strength) : VibrationEffect.DEFAULT_AMPLITUDE;
            motor.vibrate(VibrationEffect.createOneShot(milliseconds, level));
        } else {
            motor.vibrate(milliseconds);
        }
        return true;
    }
}
