/*
 * SPDX-FileCopyrightText: The LineageOS Project
 * SPDX-License-Identifier: Apache-2.0
 */

package org.lineageos.emerald.udfps;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.display.AmbientDisplayConfiguration;
import android.os.Handler;
import android.os.PowerManager;
import android.os.SystemClock;
import android.os.UserHandle;
import android.os.VibrationAttributes;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.Settings;
import android.util.Log;

/**
 * "Lift to check phone": shows the ambient (doze) screen, as a notification does, when the phone
 * is picked up with the screen off. From there the fingerprint unlocks without the full screen.
 *
 * The stock sensors HAL has a pickup sensor, "xiaomi pick up sensor" (1.0 on pickup), but as a
 * special-trigger sensor; SystemUI's DozeSensors takes one-shot sensors only (requestTriggerSensor).
 * So this listens to it while the screen is off and asks SystemUI for a pulse (DozeTriggers,
 * "com.android.systemui.doze.pulse"; SystemUI checks the proximity sensor first). On the ambient
 * screen the touch panel runs and the stock fingerprint HAL lights the sensor (local HBM) and
 * unlocks. Tested by hand on clean-2.3, 2026-10-18.
 */
class ScreenOffPulse implements SensorEventListener {
    private static final String TAG = "EmeraldUdfps";

    private static final String PICKUP_SENSOR = "xiaomi pick up sensor";
    private static final String PULSE_ACTION = "com.android.systemui.doze.pulse";
    private static final String SYSTEMUI = "com.android.systemui";
    private static final String SETTING_PICKUP_AMBIENT = "doze_pick_up_gesture_ambient";
    private static final String SETTING_PICKUP_VIBRATE = "doze_pick_up_gesture_vibrate";
    private static final long DEBOUNCE_MS = 500L;

    private final Context mContext;
    private final Handler mHandler;
    private final SensorManager mSensorManager;
    private final AmbientDisplayConfiguration mAmbientConfig;
    private final PowerManager mPowerManager;
    private final Vibrator mVibrator;
    private final Sensor mPickupSensor;
    private boolean mListening;
    private long mLastTriggerMs;

    ScreenOffPulse(Context context, Handler handler) {
        mContext = context;
        mHandler = handler;
        mSensorManager = context.getSystemService(SensorManager.class);
        mAmbientConfig = new AmbientDisplayConfiguration(context);
        mPowerManager = context.getSystemService(PowerManager.class);
        mVibrator = context.getSystemService(Vibrator.class);
        mPickupSensor = findSensor(PICKUP_SENSOR);
    }

    /** Asks SystemUI for an ambient screen pulse; it drops the request in a pocket or while pulsing. */
    static void requestPulse(Context context, UserHandle user) {
        context.sendBroadcastAsUser(new Intent(PULSE_ACTION).setPackage(SYSTEMUI), user);
    }

    void start() {
        if (mPickupSensor == null) {
            Log.e(TAG, "no " + PICKUP_SENSOR);
            return;
        }
        IntentFilter filter = new IntentFilter();
        filter.addAction(Intent.ACTION_SCREEN_ON);
        filter.addAction(Intent.ACTION_SCREEN_OFF);
        mContext.registerReceiver(new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                setListening(Intent.ACTION_SCREEN_OFF.equals(intent.getAction()));
            }
        }, filter, null, mHandler, Context.RECEIVER_NOT_EXPORTED);
        setListening(mPowerManager != null && !mPowerManager.isInteractive());
    }

    private Sensor findSensor(String type) {
        for (Sensor sensor : mSensorManager.getSensorList(Sensor.TYPE_ALL)) {
            if (type.equals(sensor.getStringType()) && sensor.isWakeUpSensor()) {
                return sensor;
            }
        }
        return null;
    }

    private void setListening(boolean listen) {
        if (listen == mListening) {
            return;
        }
        mListening = listen;
        // The setting can't change while the screen is off, so check it here: a wakeup sensor
        // left registered would wake the CPU on every pickup for nothing.
        if (listen && pickupEnabled()) {
            mSensorManager.registerListener(
                    this, mPickupSensor, SensorManager.SENSOR_DELAY_NORMAL, mHandler);
        } else if (!listen) {
            mSensorManager.unregisterListener(this);
        }
    }

    private boolean pickupEnabled() {
        // Our own user (0, persistent app): reading another user's settings needs
        // INTERACT_ACROSS_USERS_FULL.
        return mAmbientConfig.pickupGestureEnabled(UserHandle.myUserId());
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (event.values.length == 0 || event.values[0] != 1.0f) {
            return;
        }
        if (mPowerManager == null || mPowerManager.isInteractive()) {
            return;
        }
        final long now = SystemClock.uptimeMillis();
        if (now - mLastTriggerMs < DEBOUNCE_MS) {
            return;
        }
        mLastTriggerMs = now;

        final int userId = UserHandle.myUserId();
        final boolean vibrate = Settings.Secure.getIntForUser(
                mContext.getContentResolver(), SETTING_PICKUP_VIBRATE, 0, userId) != 0;
        final boolean ambient = Settings.Secure.getIntForUser(
                mContext.getContentResolver(), SETTING_PICKUP_AMBIENT, 1, userId) != 0;

        if (vibrate && mVibrator != null && mVibrator.hasVibrator()) {
            final VibrationEffect effect =
                    mVibrator.areAllEffectsSupported(VibrationEffect.EFFECT_CLICK)
                            == Vibrator.VIBRATION_EFFECT_SUPPORT_YES
                    ? VibrationEffect.createPredefined(VibrationEffect.EFFECT_CLICK)
                    : VibrationEffect.createWaveform(new long[]{0, 100}, -1);
            mVibrator.vibrate(effect,
                    VibrationAttributes.createForUsage(VibrationAttributes.USAGE_HARDWARE_FEEDBACK));
        }
        if (ambient) {
            requestPulse(mContext, UserHandle.of(userId));
        } else {
            mPowerManager.wakeUp(now, PowerManager.WAKE_REASON_GESTURE,
                    "org.lineageos.emerald.udfps:PICKUP");
        }
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {}
}
