import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/config/app_config.dart';

/// The Firestore database shared with the passenger and driver apps.
/// Use this instead of FirebaseFirestore.instance everywhere.
FirebaseFirestore get appFirestore => FirebaseFirestore.instanceFor(
  app: Firebase.app(),
  databaseId: AppConfig.firestoreDatabaseId,
);
