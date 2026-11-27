# R8 rules for release builds.
#
# WorkManager (pulled in by the Google Mobile Ads SDK) uses Room, which creates
# its database class `WorkDatabase_Impl` by reflection. R8 removed it, and the
# release app crashed at start-up with:
#   Failed to create an instance of androidx.work.impl.WorkDatabase
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
