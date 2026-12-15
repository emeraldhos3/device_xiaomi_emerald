/*
 * SPDX-FileCopyrightText: The LineageOS Project
 * SPDX-License-Identifier: Apache-2.0
 */

package org.lineageos.emerald.udfps;

import android.content.BroadcastReceiver;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.display.DisplayManager;
import android.os.Handler;
import android.os.PowerManager;
import android.provider.Settings;
import android.util.Log;
import android.view.Display;

/**
 * Suppresses AOD (doze_always_on=0) when the phone is in a pocket or face-down using
 * ALS + accelerometer (mean Z + motion variance) + proximity, with zero wakeup triggers
 * while sleeping. System wakeup/screen-on restores doze_always_on=1.
 */
final class PocketAodGuard implements DisplayManager.DisplayListener {
    private static final String TAG = "EmeraldPocketAod";
    private static final float POCKET_LUX_MAX = 3.0f;
    private static final float DESK_AZ_MIN = 6.5f;
    private static final float DESK_VAR_MAX = 0.25f;
    private static final int DELAY_CHECK_MS = 3500;
    private static final int SAMPLE_WINDOW_MS = 600;

    private final Context mContext;
    private final ContentResolver mCr;
    private final DisplayManager mDm;
    private final PowerManager mPm;
    private final SensorManager mSm;
    private final Handler mHandler;

    private final Sensor mLightSensor;
    private final Sensor mAccSensor;
    private final Sensor mProxSensor;

    private boolean mSuppressed = false;
    private boolean mChecking = false;
    private boolean mWatchingLight = false;
    private int mLastDisplayState = Display.STATE_UNKNOWN;

    private float mLastLux = Float.NaN;
    private float mLastProx = Float.NaN;
    private double mSumAz = 0.0;
    private double mSumMag = 0.0;
    private double mSumMagSq = 0.0;
    private int mAccCount = 0;

    private final Runnable mCheckRunnable = this::startSample;

    private final SensorEventListener mSampleListener = new SensorEventListener() {
        @Override
        public void onSensorChanged(SensorEvent e) {
            int t = e.sensor.getType();
            if (t == Sensor.TYPE_LIGHT) {
                mLastLux = e.values[0];
            } else if (t == Sensor.TYPE_PROXIMITY) {
                mLastProx = e.values[0];
            } else if (t == Sensor.TYPE_ACCELEROMETER) {
                double ax = e.values[0];
                double ay = e.values[1];
                double az = e.values[2];
                double mag = Math.sqrt(ax * ax + ay * ay + az * az);
                mSumAz += az;
                mSumMag += mag;
                mSumMagSq += mag * mag;
                mAccCount++;
            }
        }

        @Override
        public void onAccuracyChanged(Sensor s, int a) {}
    };

    private final SensorEventListener mLightWatchListener = new SensorEventListener() {
        @Override
        public void onSensorChanged(SensorEvent e) {
            if (e.values[0] < POCKET_LUX_MAX && !mChecking && !mSuppressed) {
                mHandler.removeCallbacks(mCheckRunnable);
                mHandler.postDelayed(mCheckRunnable, 800);
            }
        }

        @Override
        public void onAccuracyChanged(Sensor s, int a) {}
    };

    PocketAodGuard(Context context, Handler handler) {
        mContext = context;
        mCr = context.getContentResolver();
        mDm = context.getSystemService(DisplayManager.class);
        mPm = context.getSystemService(PowerManager.class);
        mSm = context.getSystemService(SensorManager.class);
        mHandler = handler;

        mLightSensor = mSm.getDefaultSensor(Sensor.TYPE_LIGHT);
        mAccSensor = mSm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        mProxSensor = mSm.getDefaultSensor(Sensor.TYPE_PROXIMITY);
    }

    void start() {
        if (mDm == null || mPm == null || mSm == null) {
            Log.w(TAG, "missing system services, pocket AOD guard disabled");
            return;
        }
        mDm.registerDisplayListener(this, mHandler);
        IntentFilter filter = new IntentFilter();
        filter.addAction(Intent.ACTION_SCREEN_OFF);
        filter.addAction(Intent.ACTION_SCREEN_ON);
        mContext.registerReceiver(new BroadcastReceiver() {
            @Override
            public void onReceive(Context c, Intent intent) {
                mHandler.post(() -> onStateUpdate());
            }
        }, filter, null, mHandler);
        onStateUpdate();
        Log.i(TAG, "started");
    }

    private void stopLightWatch() {
        if (mWatchingLight) {
            mSm.unregisterListener(mLightWatchListener);
            mWatchingLight = false;
        }
    }

    private void restoreAod() {
        if (mSuppressed) {
            Settings.Secure.putInt(mCr, Settings.Secure.DOZE_ALWAYS_ON, 1);
            mSuppressed = false;
            Log.d(TAG, "AOD restored");
        }
    }

    private void startSample() {
        if (mChecking || mSuppressed || mPm.isInteractive()) return;
        if (Settings.Secure.getInt(mCr, Settings.Secure.DOZE_ALWAYS_ON, 1) == 0) return;

        stopLightWatch();
        mChecking = true;
        mLastLux = Float.NaN;
        mLastProx = Float.NaN;
        mSumAz = 0.0;
        mSumMag = 0.0;
        mSumMagSq = 0.0;
        mAccCount = 0;

        if (mLightSensor != null) mSm.registerListener(mSampleListener, mLightSensor, SensorManager.SENSOR_DELAY_FASTEST);
        if (mAccSensor != null) mSm.registerListener(mSampleListener, mAccSensor, SensorManager.SENSOR_DELAY_FASTEST);
        if (mProxSensor != null) mSm.registerListener(mSampleListener, mProxSensor, SensorManager.SENSOR_DELAY_FASTEST);

        mHandler.postDelayed(() -> {
            mSm.unregisterListener(mSampleListener);
            mChecking = false;
            if (mPm.isInteractive()) return;

            double meanAz = mAccCount > 0 ? (mSumAz / mAccCount) : Double.NaN;
            double meanMag = mAccCount > 0 ? (mSumMag / mAccCount) : 0.0;
            double var = mAccCount > 1 ? Math.max(0.0, (mSumMagSq / mAccCount) - (meanMag * meanMag)) : 0.0;

            boolean dark = !Float.isNaN(mLastLux) && mLastLux < POCKET_LUX_MAX;
            boolean near = !Float.isNaN(mLastProx) && mLastProx < 1.0f;
            boolean stillOnDesk = mAccCount > 0 && meanAz >= DESK_AZ_MIN && var < DESK_VAR_MAX;
            boolean pocket = (dark && !stillOnDesk) || (dark && near);

            Log.d(TAG, "sample lux=" + mLastLux + " prox=" + mLastProx
                    + " az=" + meanAz + " var=" + var + " pocket=" + pocket);

            if (pocket) {
                mSuppressed = true;
                Settings.Secure.putInt(mCr, Settings.Secure.DOZE_ALWAYS_ON, 0);
            } else if (mLightSensor != null && !mWatchingLight) {
                mWatchingLight = mSm.registerListener(
                        mLightWatchListener, mLightSensor, SensorManager.SENSOR_DELAY_NORMAL);
            }
        }, SAMPLE_WINDOW_MS);
    }

    private void onStateUpdate() {
        if (mPm.isInteractive()) {
            mLastDisplayState = Display.STATE_ON;
            mHandler.removeCallbacks(mCheckRunnable);
            stopLightWatch();
            restoreAod();
        } else if (!mSuppressed && !mChecking) {
            Display d = mDm.getDisplay(Display.DEFAULT_DISPLAY);
            int st = d != null ? d.getState() : Display.STATE_UNKNOWN;
            boolean enteredDoze = (st == Display.STATE_DOZE && mLastDisplayState != Display.STATE_DOZE);
            mLastDisplayState = st;
            if (enteredDoze || !mWatchingLight) {
                mHandler.removeCallbacks(mCheckRunnable);
                mHandler.postDelayed(mCheckRunnable, enteredDoze ? 500 : DELAY_CHECK_MS);
            }
        }
    }

    @Override public void onDisplayAdded(int id) {}
    @Override public void onDisplayRemoved(int id) {}
    @Override public void onDisplayChanged(int id) {
        if (id == Display.DEFAULT_DISPLAY) onStateUpdate();
    }
}
