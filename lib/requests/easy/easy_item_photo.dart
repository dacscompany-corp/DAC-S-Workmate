/// An item's own photo from the office's list (0140) in Easy Requests.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../data/item_photos.dart';
import 'easy_widgets.dart';
import 'type_tiles.dart';

/// The item's photo, whole on a white tile; its type's drawn icon while the
/// photo loads, with no signal, and for an item that has none.
class ItemPicture extends StatelessWidget {
  const ItemPicture(this.icon, {super.key, required this.photos, required this.path, this.size = 52});

  final TileIcon icon;
  final ItemPhotos? photos;
  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) => _WithPhoto(
        photos: photos,
        path: path,
        builder: (context, file) {
          final icon = PictureTile(this.icon, size: size);
          return file == null ? icon : _PhotoBox(file, width: size, height: size, radius: size * .22, orElse: icon);
        },
      );
}

/// The item's photo, big, for the item sheet. Takes no room until there is one.
class ItemPhotoLarge extends StatelessWidget {
  const ItemPhotoLarge({super.key, required this.photos, required this.path});

  final ItemPhotos? photos;
  final String? path;

  @override
  Widget build(BuildContext context) => _WithPhoto(
        photos: photos,
        path: path,
        builder: (context, file) => file == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _PhotoBox(file, width: double.infinity, height: 170, radius: 20, orElse: const SizedBox.shrink()),
              ),
      );
}

class _PhotoBox extends StatelessWidget {
  const _PhotoBox(this.file, {required this.width, required this.height, required this.radius, required this.orElse});

  final File file;
  final double width;
  final double height;
  final double radius;

  /// While the photo opens, and in place of one the phone cannot read.
  final Widget orElse;

  @override
  Widget build(BuildContext context) {
    // Read no bigger than it is drawn: a long list holds many.
    final pixels = (height * 2 * MediaQuery.devicePixelRatioOf(context)).round();
    return Image(
      image: ResizeImage(FileImage(file), width: pixels, height: pixels, policy: ResizeImagePolicy.fit),
      fit: BoxFit.contain,
      excludeFromSemantics: true, // the item's name is beside it
      errorBuilder: (_, _, _) => orElse,
      frameBuilder: (context, image, frame, atOnce) => frame == null && !atOnce
          ? orElse // Still opening: never an empty white box.
          : Container(
              width: width,
              height: height,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: WmColors.border),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(radius - 4), child: image),
            ),
    );
  }
}

/// Gives [builder] the photo at [path] once this phone has it, else null.
class _WithPhoto extends StatefulWidget {
  const _WithPhoto({required this.photos, required this.path, required this.builder});

  final ItemPhotos? photos;
  final String? path;
  final Widget Function(BuildContext context, File? file) builder;

  @override
  State<_WithPhoto> createState() => _WithPhotoState();
}

class _WithPhotoState extends State<_WithPhoto> {
  File? _file;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(_WithPhoto old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.photos != widget.photos) _find();
  }

  void _find() {
    final photos = widget.photos;
    final path = widget.path;
    _file = path == null ? null : photos?.ready(path);
    if (photos == null || path == null || _file != null) return;
    bool here() => mounted && widget.path == path;
    unawaited(photos.photo(path, wanted: here).then((file) {
      if (file != null && here()) setState(() => _file = file);
    }));
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _file);
}
