/// The ways other Easy screens open the basket and a request (spec §6.6, §6.7,
/// C10): the Easy home and Home's rows come through here.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/requests_api.dart';
import '../domain/request_status.dart';
import '../list/requests_controller.dart';
import '../requests_services.dart';
import 'easy_basket_screen.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_track_screen.dart';

/// The basket page. Back goes to where it was opened from.
Future<void> openBasket(BuildContext context, EasyRequestsController c, RequestsController list, RequestsServices s) =>
    Navigator.of(context).push<void>(basketRoute(c, list, s));

/// The My request page for the request under [key] (a draft's id, or the
/// server's id). It follows the request when its key changes on landing (C22).
Future<void> openTrack(BuildContext context, EasyRequestsController c, RequestsController list, RequestsServices s, String key) {
  unawaited(list.refresh());
  return Navigator.of(context).push<void>(trackRoute(c, list, s, key));
}

/// A draft becomes the basket (P6: a basket that had items is kept in My
/// requests, and the worker is told); anything else opens its page (C10).
Future<void> easyOpenEntry(BuildContext context, EasyRequestsController c, RequestsController list, RequestsServices s, RequestEntry e) async {
  if (e.state != SyncState.draft) return openTrack(context, c, list, s, e.key);
  final messenger = ScaffoldMessenger.of(context);
  final setAside = await c.openDraft(e.key);
  if (!context.mounted) return;
  // The draft is gone (sent or deleted since the list was read): no basket to show.
  if (c.basket?.draft.id != e.key) {
    unawaited(list.refresh());
    return;
  }
  if (setAside) {
    messenger.clearSnackBars();
    messenger.showSnackBar(const SnackBar(content: Text(easyEarlierKept)));
  }
  return openBasket(context, c, list, s);
}
