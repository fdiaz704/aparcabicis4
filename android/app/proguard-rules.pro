# android/app/proguard-rules.pro
# Reglas de R8 para release, además de las que añade Flutter.

# flutter_local_notifications guarda cada aviso programado como JSON (Gson) y
# lo relee al dispararse la alarma y al reiniciar el móvil. El plugin no trae
# reglas propias: sin estas, R8 renombra o vacía sus clases y el aviso
# programado no se puede reconstruir con la app cerrada.
-keep class com.dexterous.** { *; }

## Gson (las del ejemplo del plugin)
# Gson lee los tipos genéricos de los campos, que R8 quita por defecto.
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn sun.misc.**

-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Evita que R8 deje a null los campos de los objetos de datos.
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# Conserva las firmas genéricas de TypeToken y sus subclases (R8 3.0+).
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
