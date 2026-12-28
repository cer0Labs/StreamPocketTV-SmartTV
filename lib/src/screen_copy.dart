import 'dart:math';

import 'package:lg_tv/lg_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

import 'copy.dart';
import 'guide.dart';
import 'screens.dart';
import 'tv_app.dart';

/// Lo que dice la pantalla en la que está [guide], con sus huecos rellenos: el nombre de la tele, el número que toca…
ScreenCopy copyFor(Guide guide, Copy copy) {
  final parts = guide.addressParts;
  final part = parts[guide.box];
  return copy.of(
    guide.screen,
    variant: switch (guide.screen) {
      Screen.found when guide.tvs.first is LgInfo => 'lg',
      Screen.found when guide.tvs.first is VidaaInfo => 'vidaa',
      Screen.upToDate when guide.brand == TvBrand.lg && guide.isLgRenewed => 'lgAuto',
      Screen.lgKeep => guide.isLgRenewed ? 'auto' : '',
      Screen.tooOld || Screen.done || Screen.anotherDay || Screen.upToDate || Screen.appGone when guide.brand == TvBrand.lg => 'lg',
      Screen.tooOld || Screen.anotherDay || Screen.upToDate when guide.brand == TvBrand.vidaa => 'vidaa',
      Screen.lgStore || Screen.lgModeOn || Screen.lgKeyServer || Screen.lgCode || Screen.vidaaPin => guide.variant,
      Screen.found => guide.willAskAccount(guide.tvs.first) ? 'account' : '',
      Screen.newVersion => guide.knownName.isEmpty ? '' : 'several',
      Screen.allowAgain => guide.tvs.length > 1 ? 'several' : '',
      Screen.chooseApps => guide.home.name,
      Screen.compare => guide.isFilledByPhone ? 'phone' : 'hand',
      Screen.boxWithPhone || Screen.boxByHand => guide.box == 0 ? 'first' : 'next',
      _ => '',
    },
    values: {
      'app': 'StreamPocketTV',
      'name': guide.screen == Screen.newVersion ? guide.knownName : tvName(guide, copy),
      'percent': '${(guide.progress * 100).floor()}',
      'part': part,
      'previous': parts[max(0, guide.box - 1)],
      'partSpoken': _spoken(part),
      'addressSpoken': parts.map(_spoken).join('. '),
      'ordinal': copy.fixed('ordinal${guide.box + 1}'),
      'target': guide.deletesOwn ? 'StreamPocketTV' : copy.fixed('anyApp'),
      'permission': copy.fixed(guide.phone.isIPhone ? 'permissionIphone' : 'permissionAndroid'),
      'tvAllow': copy.tv('allow'),
      'tvApps': copy.tv('apps'),
      'tvAppSettings': copy.tv('appSettings'),
      'tvDone': copy.tv('done'),
      'tvAccept': copy.tv('accept'),
      'tvCancel': copy.tv('cancel'),
      'tvClose': copy.tv('close'),
      'tvDelete': copy.tv('delete'),
    },
  );
}

/// El nombre que le ha puesto su dueño a la tele de la que se habla.
String tvName(Guide guide, Copy copy) => nameOf(guide.tvs.firstOrNull ?? guide.tv, copy);

/// El nombre que le ha puesto su dueño a [tv], o «Tele Samsung», «Tele LG» o «Tele Hisense» si no tiene.
String nameOf(HomeTv? tv, Copy copy) => switch (tv?.name ?? '') {
  '' => copy.fixed(switch (tv) {
    LgInfo() => 'unknownLg',
    VidaaInfo() => 'unknownVidaa',
    _ => 'unknownTv',
  }),
  final name => name,
};

/// Un número dicho cifra a cifra: 192 se lee «1, 9, 2».
String _spoken(String number) => number.split('').join(', ');
