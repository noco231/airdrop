package ru.airconnect.airdrop_connect

import android.app.*
import android.content.*
import android.os.*
import android.net.Uri
import android.provider.Settings
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private lateinit var bridge: MethodChannel
    private var ready = false
    private val pending = mutableListOf<String>()
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        bridge = MethodChannel(engine.dartExecutor.binaryMessenger,"air/native")
        bridge.setMethodCallHandler { call,result ->
            when(call.method) {
                "start" -> {
                    ready=true
                    if(Build.VERSION.SDK_INT>=33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=0)
                        requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"),22)
                    val service=Intent(this,AirService::class.java)
                    try {
                        if(Build.VERSION.SDK_INT>=26) startForegroundService(service) else startService(service)
                    } catch(_:Exception){bridge.invokeMethod("error","Не удалось включить фоновый режим")}
                    result.success(pending.toList())
                    pending.clear()
                }
                "access" -> {
                    val ok=if(Build.VERSION.SDK_INT>=30) Environment.isExternalStorageManager() else checkSelfPermission("android.permission.WRITE_EXTERNAL_STORAGE")==0
                    if(!ok){
                        if(Build.VERSION.SDK_INT>=30) startActivity(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,Uri.parse("package:"+packageName)))
                        else requestPermissions(arrayOf("android.permission.WRITE_EXTERNAL_STORAGE","android.permission.READ_EXTERNAL_STORAGE"),23)
                    }
                    result.success(ok)
                }
                "notify" -> {
                    getSystemService(NotificationManager::class.java).notify(43,notice(this,call.arguments.toString()))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        share(intent)
    }
    override fun onNewIntent(intent:Intent){super.onNewIntent(intent);share(intent)}
    @Suppress("DEPRECATION")
    private fun share(i:Intent){
        val items=when(i.action){
            Intent.ACTION_SEND -> listOfNotNull(i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE -> i.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: return
            else -> return
        }
        Thread {
            val files=mutableListOf<String>()
            for(uri in items)try{
                if(uri.scheme!="content")continue
                val name=contentResolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{
                    if(it.moveToFirst())it.getString(0) else null
                } ?: "Файл"
                val dir=tempFolder(cacheDir)
                val f=File(dir,File(name).name)
                if(f.canonicalFile.parentFile!=dir.canonicalFile)continue
                contentResolver.openInputStream(uri)!!.use { input -> f.outputStream().use { input.copyTo(it,262144) } }
                files.add(f.path)
            }catch(_:Exception){runOnUiThread{bridge.invokeMethod("error","Не удалось прочитать файл")}}
            runOnUiThread{if(ready)bridge.invokeMethod("share",files) else pending.addAll(files)}
        }.start()
    }
}
private fun tempFolder(root:File)=File(root,"share-"+java.util.UUID.randomUUID()).apply{mkdirs()}
@Suppress("DEPRECATION")
fun notice(c:Context,text:String):Notification{
    val manager=c.getSystemService(NotificationManager::class.java)
    val b=if(Build.VERSION.SDK_INT>=26){
        manager.createNotificationChannel(NotificationChannel("air","Обмен файлами",NotificationManager.IMPORTANCE_DEFAULT))
        Notification.Builder(c,"air")
    }else Notification.Builder(c)
    return b.setSmallIcon(android.R.drawable.stat_sys_upload_done).setContentTitle("AirDrop Connect")
        .setContentText(text).setContentIntent(PendingIntent.getActivity(c,0,Intent(c,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)).build()
}
class AirService:Service(){
    override fun onBind(i:Intent?)=null
    override fun onCreate(){super.onCreate();startForeground(42,notice(this,"Обмен по Wi-Fi включён"))}
    override fun onTaskRemoved(rootIntent:Intent?){stopSelf()}
}
