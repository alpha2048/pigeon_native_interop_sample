package com.example.pigeon_method_channel_sample

import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private val greetingApi: GreetingApi by lazy { GreetingApiImpl(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        GreetingApi.setUp(flutterEngine.dartExecutor.binaryMessenger, greetingApi)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        GreetingApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

// Same behavior as apps/native_interop, so only the Pigeon transport differs.
private class GreetingApiImpl(private val context: Context) : GreetingApi {
    override fun saveDataSync(value: String) {
        val saved = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit().putString("flutter.savedData", value).commit()
        if (!saved) {
            throw FlutterError("save-failed", "SharedPreferencesへの保存に失敗しました。")
        }
    }

    override suspend fun saveDataAsync(value: String) {
        withContext(Dispatchers.IO) {
            saveDataSync(value)
        }
    }

    override fun getGreeting(): String {
        val saved = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.savedData", "データなし") ?: "データなし"
        return "Hello, Android ${Build.VERSION.SDK_INT}! with data: $saved"
    }
}
