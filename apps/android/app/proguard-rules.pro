# R8 rules for the LinePaycheck Android release build.
#
# Saved pay data, encrypted backups, portable archives, the activity ledger and
# rememberSaveable state are all read and written with Gson reflection. Gson maps JSON
# keys to field names, so every field and enum constant in LinePay's own packages
# keeps its name. Renaming any of them would make existing saved data unreadable.
# Classes themselves may still be renamed and unused code removed.

-keepattributes Signature, InnerClasses, EnclosingMethod, *Annotation*

-keepclassmembers class com.streamentry.linepay.** {
    <fields>;
}

-keepclassmembers enum com.streamentry.linepay.** {
    <fields>;
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# Gson creates objects through the class; keep the classes it is handed from being
# merged away or made abstract, while still allowing them to be renamed.
-keep,allowobfuscation class com.streamentry.linepay.** {
    <init>(...);
}
