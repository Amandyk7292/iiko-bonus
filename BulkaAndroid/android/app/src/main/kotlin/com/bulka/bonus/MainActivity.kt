package com.bulka.bonus

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityTokenRequest
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.net.HttpCookie

class MainActivity : FlutterActivity() {
    private var walkingRewards: WalkingRewardsBridge? = null
    private val orderStatusChannel = "com.bulka.bonus/order_status"
    private val orderNotificationChannel = "bulka_order_status"
    private val staffOrderNotificationChannel = "bulka_staff_orders"
    private val orderNotificationId = 4021

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(
                    staffOrderNotificationChannel,
                    getString(R.string.notification_channel_staff_orders_name),
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = getString(R.string.notification_channel_staff_orders_description)
                    enableVibration(true)
                    setShowBadge(true)
                    lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                },
            )
            manager.createNotificationChannel(
                NotificationChannel(
                    "bulka_bonus_notifications",
                    getString(R.string.notification_channel_general_name),
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = getString(R.string.notification_channel_general_description)
                },
            )
            manager.createNotificationChannel(
                NotificationChannel(
                    orderNotificationChannel,
                    getString(R.string.notification_channel_order_name),
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = getString(R.string.notification_channel_order_description)
                    setShowBadge(false)
                    lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                },
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        walkingRewards?.dispose()
        walkingRewards = WalkingRewardsBridge(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.bulka.bonus/walking_rewards")
            .setMethodCallHandler { call, result ->
                walkingRewards?.handle(call, result) ?: result.error("WALKING_DEVICE_ERROR", null, null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.bulka.bonus/referral_device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "androidId" -> result.success(
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID),
                    )
                    "proof" -> {
                        val nonce = call.argument<String>("nonce")
                        if (nonce == null || !nonce.matches(Regex("[A-Za-z0-9_-]{43}"))) {
                            result.error("INVALID_CHALLENGE", "Invalid device challenge", null)
                        } else {
                            IntegrityManagerFactory.create(applicationContext)
                                .requestIntegrityToken(IntegrityTokenRequest.builder().setNonce(nonce).build())
                                .addOnSuccessListener { result.success(it.token()) }
                                .addOnFailureListener { result.error("DEVICE_CHECK_UNAVAILABLE", "Device check unavailable", null) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.bulka.bonus/admin_session")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installCookie" -> installAdminCookie(call.arguments as? Map<*, *> ?: emptyMap<String, Any>(), result)
                    "readCookie" -> {
                        val cookie = CookieManager.getInstance().getCookie("https://bulka.com.kz/admin")
                            ?.split(';')?.map { it.trim() }?.firstOrNull { it.startsWith("bulka_admin=") }
                        result.success(cookie)
                    }
                    "clearCookie" -> {
                        val manager = CookieManager.getInstance()
                        manager.setCookie("https://bulka.com.kz/admin", "bulka_admin=; Max-Age=0; Path=/admin; Secure; HttpOnly; SameSite=Strict") {
                            manager.flush()
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, orderStatusChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateOrderStatus" -> {
                        showOrderStatus(call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                        result.success(null)
                    }
                    "clearOrderStatus" -> {
                        getSystemService(NotificationManager::class.java)
                            .cancel(orderNotificationId)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (walkingRewards?.onRequestPermissionsResult(requestCode) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        walkingRewards?.dispose()
        walkingRewards = null
        super.onDestroy()
    }

    private fun installAdminCookie(payload: Map<*, *>, result: MethodChannel.Result) {
        val url = payload["url"] as? String
        val header = payload["cookie"] as? String ?: ""
        val cookie = try { HttpCookie.parse(header).singleOrNull() } catch (_: Exception) { null }
        if (url != "https://bulka.com.kz/admin" || header.length > 8192 ||
            header.contains('\r') || header.contains('\n') ||
            !header.contains("samesite=strict", ignoreCase = true) ||
            cookie == null || cookie.name != "bulka_admin" || cookie.value.isNullOrEmpty() ||
            cookie.path != "/admin" || cookie.domain != null || !cookie.secure || !cookie.isHttpOnly) {
            result.success(false)
            return
        }
        // Use the server's Set-Cookie header so HttpOnly, Secure, SameSite and
        // expiry remain intact in the WebView's own cookie store.
        val manager = CookieManager.getInstance()
        manager.setCookie(url, header) { installed ->
            if (installed) manager.flush()
            result.success(installed)
        }
    }

    private fun deliveryRoute(progress: Double): Bitmap {
        val bitmap = Bitmap.createBitmap(780, 96, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val ink = Color.rgb(81, 39, 14)
        val pen = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
            color = ink
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            strokeWidth = 4f
        }
        canvas.drawPath(Path().apply {
            moveTo(4f, 48f); lineTo(10f, 30f); lineTo(44f, 30f); lineTo(50f, 48f)
            for (x in 50 downTo 16 step 12) quadTo(x - 6f, 57f, x - 12f, 48f)
            quadTo(9f, 57f, 4f, 48f)
            moveTo(9f, 54f); lineTo(9f, 70f); lineTo(45f, 70f); lineTo(45f, 54f)
            moveTo(22f, 70f); lineTo(22f, 59f); lineTo(32f, 59f); lineTo(32f, 70f)
            moveTo(733f, 47f); lineTo(753f, 29f); lineTo(774f, 47f); lineTo(774f, 70f)
            lineTo(760f, 70f); lineTo(760f, 55f); lineTo(746f, 55f); lineTo(746f, 70f)
            lineTo(733f, 70f); close()
        }, pen)
        pen.strokeWidth = 10f
        pen.alpha = 48
        canvas.drawLine(76f, 52f, 704f, 52f, pen)
        pen.alpha = 255
        val x = 76f + 628f * progress.toFloat()
        canvas.drawLine(76f, 52f, x, 52f, pen)
        val rider = BitmapFactory.decodeResource(resources, R.drawable.delivery_courier)
        val center = x.coerceIn(103f, 677f)
        canvas.drawBitmap(rider, null, RectF(center - 46, 1f, center + 46, 93f), pen)
        return bitmap
    }

    private fun showOrderStatus(payload: Map<*, *>) {
        val number = (payload["orderNumber"] as? Number)?.toInt() ?: return
        val language = payload["language"]?.toString()
        val status = payload["status"]?.toString()?.trim().orEmpty()
        val branch = payload["branch"]?.toString()?.trim().orEmpty()
        val etaMillis = (payload["etaMillis"] as? Number)?.toLong()
        val progress = ((payload["progress"] as? Number)?.toDouble() ?: 0.0)
            .coerceIn(0.0, 1.0)
        val delivery = payload["fulfillmentType"] == "delivery"
        val orderId = payload["orderId"]?.toString().orEmpty()
        val eta = etaMillis?.takeIf { !delivery || it > System.currentTimeMillis() }?.let {
            SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(it))
        }
        val text = listOfNotNull(
            status.ifEmpty { localizedString(language, R.string.order_notification_updating) },
            eta?.let { localizedString(language, R.string.order_notification_eta, it) },
        ).joinToString(" · ")
        val openIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("bulka://orders").buildUpon().apply {
                if (delivery && orderId.isNotEmpty()) {
                    appendQueryParameter("id", orderId)
                    appendQueryParameter("track", "1")
                }
            }.build(),
            this,
            MainActivity::class.java,
        ).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            orderNotificationId,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, orderNotificationChannel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val publicBuilder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, orderNotificationChannel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val publicVersion = publicBuilder
            .setSmallIcon(R.drawable.ic_order_status)
            .setColor(Color.rgb(109, 51, 23))
            .setContentTitle(localizedString(language, R.string.order_notification_private_title))
            .setContentText(localizedString(language, R.string.order_notification_private_body))
            .setContentIntent(pendingIntent)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .build()
        if (delivery && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val heading = localizedString(language, R.string.order_notification_title, number)
            val route = deliveryRoute(progress)
            fun card(expanded: Boolean) = RemoteViews(packageName, R.layout.order_delivery).apply {
                val visibility = if (expanded) View.VISIBLE else View.GONE
                setViewVisibility(R.id.delivery_heading, visibility)
                setViewVisibility(R.id.delivery_progress, visibility)
                setTextViewText(R.id.delivery_heading, "Bulka Bakery    ·    $heading")
                setTextViewText(R.id.delivery_state, status.ifBlank { heading })
                setTextViewText(R.id.delivery_time, eta?.let {
                    localizedString(language, R.string.order_notification_eta, it)
                } ?: "")
                if (expanded) setImageViewBitmap(R.id.delivery_progress, route)
            }
            builder.setStyle(Notification.DecoratedCustomViewStyle())
                .setCustomContentView(card(false))
                .setCustomBigContentView(card(true))
        } else {
            builder.setProgress(100, (progress * 100).toInt(), false)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_order_status)
            .setColor(Color.rgb(109, 51, 23))
            .setContentTitle(localizedString(language, R.string.order_notification_title, number))
            .setContentText(text)
            .setContentIntent(pendingIntent)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setAutoCancel(false)
            .also {
                val expiresAt = (payload["liveActivityExpiresAtMillis"] as? Number)?.toLong()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && expiresAt != null) {
                    it.setTimeoutAfter((expiresAt - System.currentTimeMillis()).coerceAtLeast(1L))
                }
            }
            .also { if (branch.isNotEmpty()) it.setSubText(branch) }
            .build()
        getSystemService(NotificationManager::class.java)
            .notify(orderNotificationId, notification)
    }

    private fun localizedString(language: String?, resourceId: Int, vararg args: Any): String {
        val languageTag = when (language?.lowercase(Locale.ROOT)) {
            "kk", "kz" -> "kk"
            "en" -> "en"
            else -> "ru"
        }
        val configuration = Configuration(resources.configuration).apply {
            setLocale(Locale.forLanguageTag(languageTag))
        }
        return createConfigurationContext(configuration).getString(resourceId, *args)
    }
}
