# flutter_local_notifications reads scheduled alarms with Gson's
# TypeToken<ArrayList<NotificationDetails>>. R8 must retain the generic type.
-keepattributes Signature
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
