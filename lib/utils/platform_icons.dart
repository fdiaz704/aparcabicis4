import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'app_platform.dart';

/// Platform-adaptive icons that provide native look and feel on both iOS and Android
class PlatformIcons {
  
  // Navigation Icons
  static IconData get back => AppPlatform.isIOS ? CupertinoIcons.back : Icons.arrow_back;
  static IconData get close => AppPlatform.isIOS ? CupertinoIcons.xmark : Icons.close;
  static IconData get menu => AppPlatform.isIOS ? CupertinoIcons.list_bullet : Icons.menu;
  static IconData get more => AppPlatform.isIOS ? CupertinoIcons.ellipsis : Icons.more_vert;
  static IconData get chevronRight => AppPlatform.isIOS ? CupertinoIcons.chevron_right : Icons.chevron_right;
  static IconData get chevronLeft => AppPlatform.isIOS ? CupertinoIcons.chevron_left : Icons.chevron_left;
  static IconData get chevronDown => AppPlatform.isIOS ? CupertinoIcons.chevron_down : Icons.keyboard_arrow_down;
  static IconData get chevronUp => AppPlatform.isIOS ? CupertinoIcons.chevron_up : Icons.keyboard_arrow_up;

  // Communication Icons
  static IconData get phone => AppPlatform.isIOS ? CupertinoIcons.phone : Icons.phone;
  static IconData get mail => AppPlatform.isIOS ? CupertinoIcons.mail : Icons.email;
  static IconData get message => AppPlatform.isIOS ? CupertinoIcons.chat_bubble : Icons.message;

  // Action Icons
  static IconData get add => AppPlatform.isIOS ? CupertinoIcons.add : Icons.add;
  static IconData get remove => AppPlatform.isIOS ? CupertinoIcons.minus : Icons.remove;
  static IconData get edit => AppPlatform.isIOS ? CupertinoIcons.pencil : Icons.edit;
  static IconData get delete => AppPlatform.isIOS ? CupertinoIcons.delete : Icons.delete;
  static IconData get share => AppPlatform.isIOS ? CupertinoIcons.share : Icons.share;
  static IconData get download => AppPlatform.isIOS ? CupertinoIcons.cloud_download : Icons.download;
  static IconData get upload => AppPlatform.isIOS ? CupertinoIcons.cloud_upload : Icons.upload;
  static IconData get refresh => AppPlatform.isIOS ? CupertinoIcons.refresh : Icons.refresh;

  // Status Icons
  static IconData get checkmark => AppPlatform.isIOS ? CupertinoIcons.checkmark : Icons.check;
  static IconData get checkmarkCircle => AppPlatform.isIOS ? CupertinoIcons.checkmark_circle : Icons.check_circle;
  static IconData get error => AppPlatform.isIOS ? CupertinoIcons.exclamationmark_circle : Icons.error;
  static IconData get warning => AppPlatform.isIOS ? CupertinoIcons.exclamationmark_triangle : Icons.warning;
  static IconData get info => AppPlatform.isIOS ? CupertinoIcons.info_circle : Icons.info;

  // Content Icons
  static IconData get search => AppPlatform.isIOS ? CupertinoIcons.search : Icons.search;
  static IconData get filter => AppPlatform.isIOS ? CupertinoIcons.line_horizontal_3_decrease : Icons.filter_list;
  static IconData get sort => AppPlatform.isIOS ? CupertinoIcons.arrow_up_down : Icons.sort;
  static IconData get calendar => AppPlatform.isIOS ? CupertinoIcons.calendar : Icons.calendar_today;
  static IconData get clock => AppPlatform.isIOS ? CupertinoIcons.clock : Icons.access_time;
  static IconData get location => AppPlatform.isIOS ? CupertinoIcons.location : Icons.location_on;
  static IconData get locationFill => AppPlatform.isIOS ? CupertinoIcons.location_solid : Icons.location_on;

  // Settings Icons
  static IconData get settings => AppPlatform.isIOS ? CupertinoIcons.settings : Icons.settings;
  static IconData get profile => AppPlatform.isIOS ? CupertinoIcons.person : Icons.person;
  static IconData get help => AppPlatform.isIOS ? CupertinoIcons.question : Icons.help_outline;
  static IconData get about => AppPlatform.isIOS ? CupertinoIcons.info_circle : Icons.info_outline;
  static IconData get privacy => AppPlatform.isIOS ? CupertinoIcons.lock : Icons.privacy_tip;
  static IconData get security => AppPlatform.isIOS ? CupertinoIcons.lock : Icons.security;

  // App-specific Icons
  static IconData get bike => Icons.directions_bike;
  static IconData get parking => AppPlatform.isIOS ? CupertinoIcons.car_detailed : Icons.local_parking;
  static IconData get reservation => calendar;
  static IconData get history => AppPlatform.isIOS ? CupertinoIcons.clock : Icons.history;
  static IconData get favorite => AppPlatform.isIOS ? CupertinoIcons.heart : Icons.favorite;
  static IconData get favoriteBorder => AppPlatform.isIOS ? CupertinoIcons.heart : Icons.favorite_border;
  static IconData get star => AppPlatform.isIOS ? CupertinoIcons.star : Icons.star;
  static IconData get starBorder => AppPlatform.isIOS ? CupertinoIcons.star : Icons.star_border;

  // Visibility Icons
  static IconData get visibility => AppPlatform.isIOS ? CupertinoIcons.eye : Icons.visibility;
  static IconData get visibilityOff => AppPlatform.isIOS ? CupertinoIcons.eye_slash : Icons.visibility_off;

  // Media Icons
  static IconData get play => AppPlatform.isIOS ? CupertinoIcons.play : Icons.play_arrow;
  static IconData get pause => AppPlatform.isIOS ? CupertinoIcons.pause : Icons.pause;
  static IconData get stop => AppPlatform.isIOS ? CupertinoIcons.stop : Icons.stop;

  // System Icons
  static IconData get home => AppPlatform.isIOS ? CupertinoIcons.home : Icons.home;
  static IconData get notifications => AppPlatform.isIOS ? CupertinoIcons.bell : Icons.notifications;
  static IconData get notificationsOff => AppPlatform.isIOS ? CupertinoIcons.bell_slash : Icons.notifications_off;
  static IconData get language => AppPlatform.isIOS ? CupertinoIcons.globe : Icons.language;
  static IconData get darkMode => AppPlatform.isIOS ? CupertinoIcons.moon : Icons.dark_mode;
  static IconData get lightMode => AppPlatform.isIOS ? CupertinoIcons.sun_max : Icons.light_mode;

  // Tab Bar Icons (commonly used in bottom navigation)
  static IconData get homeTab => AppPlatform.isIOS ? CupertinoIcons.house : Icons.home_outlined;
  static IconData get homeTabFilled => AppPlatform.isIOS ? CupertinoIcons.house_fill : Icons.home;
  static IconData get searchTab => AppPlatform.isIOS ? CupertinoIcons.search : Icons.search_outlined;
  static IconData get searchTabFilled => AppPlatform.isIOS ? CupertinoIcons.search : Icons.search;
  static IconData get profileTab => AppPlatform.isIOS ? CupertinoIcons.person : Icons.person_outline;
  static IconData get profileTabFilled => AppPlatform.isIOS ? CupertinoIcons.person_fill : Icons.person;
  static IconData get settingsTab => AppPlatform.isIOS ? CupertinoIcons.settings : Icons.settings_outlined;
  static IconData get settingsTabFilled => AppPlatform.isIOS ? CupertinoIcons.gear : Icons.settings;

  // Form Icons
  static IconData get textField => AppPlatform.isIOS ? CupertinoIcons.text_cursor : Icons.text_fields;
  static IconData get password => AppPlatform.isIOS ? CupertinoIcons.lock : Icons.lock_outline;
  static IconData get user => AppPlatform.isIOS ? CupertinoIcons.person : Icons.person_outline;
  static IconData get key => AppPlatform.isIOS ? CupertinoIcons.lock : Icons.key;

  // Status and Feedback Icons
  static IconData get success => AppPlatform.isIOS ? CupertinoIcons.checkmark_circle_fill : Icons.check_circle;
  static IconData get errorFilled => AppPlatform.isIOS ? CupertinoIcons.exclamationmark_circle_fill : Icons.error;
  static IconData get warningFilled => AppPlatform.isIOS ? CupertinoIcons.exclamationmark_triangle_fill : Icons.warning_amber;
  static IconData get infoFilled => AppPlatform.isIOS ? CupertinoIcons.info_circle_fill : Icons.info;


  /// Get platform-appropriate icon size for different contexts
  static double getIconSize(IconSize size) {
    switch (size) {
      case IconSize.small:
        return AppPlatform.isIOS ? 16.0 : 18.0;
      case IconSize.medium:
        return AppPlatform.isIOS ? 20.0 : 24.0;
      case IconSize.large:
        return AppPlatform.isIOS ? 28.0 : 32.0;
      case IconSize.extraLarge:
        return AppPlatform.isIOS ? 36.0 : 40.0;
    }
  }

  /// Get platform-appropriate icon color for different states
  static Color getIconColor(BuildContext context, IconColorType type) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    if (AppPlatform.isIOS) {
      switch (type) {
        case IconColorType.primary:
          return CupertinoColors.systemBlue;
        case IconColorType.secondary:
          return isDark ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2;
        case IconColorType.success:
          return CupertinoColors.systemGreen;
        case IconColorType.error:
          return CupertinoColors.systemRed;
        case IconColorType.warning:
          return CupertinoColors.systemOrange;
        case IconColorType.info:
          return CupertinoColors.systemBlue;
        case IconColorType.disabled:
          return isDark ? CupertinoColors.systemGrey2 : CupertinoColors.systemGrey3;
      }
    } else {
      switch (type) {
        case IconColorType.primary:
          return theme.primaryColor;
        case IconColorType.secondary:
          return theme.colorScheme.secondary;
        case IconColorType.success:
          return Colors.green;
        case IconColorType.error:
          return theme.colorScheme.error;
        case IconColorType.warning:
          return Colors.orange;
        case IconColorType.info:
          return Colors.blue;
        case IconColorType.disabled:
          return theme.disabledColor;
      }
    }
  }
}

enum IconSize {
  small,
  medium,
  large,
  extraLarge,
}

enum IconColorType {
  primary,
  secondary,
  success,
  error,
  warning,
  info,
  disabled,
}
