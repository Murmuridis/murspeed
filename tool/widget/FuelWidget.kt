package com.murmuridis.murspeed

import android.Manifest
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.app.PendingIntent
import android.widget.RemoteViews
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.concurrent.thread

/** Виджет: ближайшая заправка 95 E10 с нормальной ценой (категория «норма»). */
class FuelWidget : AppWidgetProvider() {

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        refresh(ctx, mgr, ids)
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action == ACTION_REFRESH) {
            val mgr = AppWidgetManager.getInstance(ctx)
            refresh(ctx, mgr, mgr.getAppWidgetIds(ComponentName(ctx, FuelWidget::class.java)))
        } else {
            super.onReceive(ctx, intent)
        }
    }

    private fun refresh(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        if (ids.isEmpty()) return
        show(ctx, mgr, ids, "Ищу…", "", "", null, null)
        val pending = goAsync()
        thread {
            try {
                val (lat, lng) = position(ctx)
                val c = URL(String.format(Locale.US, "https://murfuel.pages.dev/api/nearest?lat=%.5f&lng=%.5f&r=15", lat, lng))
                    .openConnection() as HttpURLConnection
                c.connectTimeout = 10000
                c.readTimeout = 20000
                val body = c.inputStream.bufferedReader().use { it.readText() }
                val st = JSONObject(body).optJSONObject("station")
                if (st == null) {
                    show(ctx, mgr, ids, "Нет заправок с нормальной ценой", "в радиусе 15 км", "", null, null)
                } else {
                    val dist = st.optDouble("dist", 0.0)
                    val addr = st.optString("addr", "")
                    val price = if (st.optBoolean("exact") && !st.isNull("price"))
                        String.format(Locale.US, "%.3f €", st.getDouble("price")) else "€ норма"
                    show(
                        ctx, mgr, ids,
                        st.optString("name", "Заправка"),
                        String.format(Locale.US, "%.1f км · %s", dist, addr),
                        price,
                        st.optDouble("lat"), st.optDouble("lng"),
                    )
                }
            } catch (e: Exception) {
                show(ctx, mgr, ids, "Нет связи", "нажмите ⟳, чтобы повторить", "", null, null)
            } finally {
                pending.finish()
            }
        }
    }

    private fun position(ctx: Context): Pair<Double, Double> {
        try {
            val sp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val v = sp.getString("flutter.fuel_lastPos", null)
            if (v != null) {
                val p = v.split(",")
                return Pair(p[0].toDouble(), p[1].toDouble())
            }
        } catch (_: Exception) {}
        try {
            if (ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
                for (p in lm.getProviders(true)) {
                    val l = lm.getLastKnownLocation(p)
                    if (l != null) return Pair(l.latitude, l.longitude)
                }
            }
        } catch (_: Exception) {}
        return Pair(51.6167, 5.5486)
    }

    private fun show(
        ctx: Context, mgr: AppWidgetManager, ids: IntArray,
        name: String, sub: String, price: String, lat: Double?, lng: Double?,
    ) {
        for (id in ids) {
            val v = RemoteViews(ctx.packageName, R.layout.fuel_widget)
            v.setTextViewText(R.id.fw_name, name)
            v.setTextViewText(R.id.fw_sub, sub)
            v.setTextViewText(R.id.fw_price, price)
            val rf = PendingIntent.getBroadcast(
                ctx, 0,
                Intent(ctx, FuelWidget::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            v.setOnClickPendingIntent(R.id.fw_refresh, rf)
            val open: Intent = if (lat != null && lng != null) {
                Intent(Intent.ACTION_VIEW, Uri.parse(String.format(Locale.US, "geo:%f,%f?q=%f,%f(%s)", lat, lng, lat, lng, Uri.encode(name))))
            } else {
                ctx.packageManager.getLaunchIntentForPackage(ctx.packageName) ?: Intent()
            }
            v.setOnClickPendingIntent(
                R.id.fw_root,
                PendingIntent.getActivity(ctx, 1, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
            )
            mgr.updateAppWidget(id, v)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.murmuridis.murspeed.FUEL_WIDGET_REFRESH"
    }
}
