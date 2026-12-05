package com.abedalkareem.games_services.util

import android.app.Activity
import android.graphics.drawable.Drawable
import android.net.Uri
import com.google.android.gms.common.images.ImageManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine

class AppImageLoader {
  suspend fun loadImageFromUri(activity: Activity, uri: Uri): String {
    // ImageManager.loadImage() must be called on the main thread (#213).
    val drawable = suspendCoroutine<Drawable?> { continuation ->
      val imageManager = ImageManager.create(activity)
      imageManager.loadImage({ _, drawable, _ ->
        continuation.resume(drawable)
      }, uri)
    }
    // The PNG re-encode and Base64 run at full resolution; keep them off the
    // main thread.
    return withContext(Dispatchers.Default) { drawable?.getBase64FromUri() ?: "" }
  }
}