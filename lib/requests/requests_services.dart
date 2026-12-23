import 'package:flutter/material.dart';

import '../history/data/history_api.dart';
import 'camera/request_camera_screen.dart';
import 'data/item_photos.dart';
import 'data/requests_api.dart';

/// Opens the camera; the raw capture's path, or null when the worker backed out.
typedef TakePhoto = Future<String?> Function(BuildContext context);

Future<String?> realTakePhoto(BuildContext context) => Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const RequestCameraScreen(), fullscreenDialog: true),
    );

/// Everything the Requests screens need, built once in main.dart.
class RequestsServices {
  const RequestsServices({required this.api, this.takePhoto = realTakePhoto, this.changed, this.history, this.itemPhotos});

  final RequestsApi api;
  final TakePhoto takePhoto;

  /// Fires when the live app's background drain settled queued operations.
  final Listenable? changed;

  /// Find Previous Item (Stage 1b); null hides it, e.g. when its database
  /// could not open.
  final HistoryApi? history;

  /// The office's item photos, for Easy Requests; null shows the drawn icons.
  final ItemPhotos? itemPhotos;
}
