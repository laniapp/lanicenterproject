// File: lib/models/app_vertical.dart
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

/// Top app verticals (iBazzar clone): Shop / Cars / Real Estate / Marketplace.
enum AppVertical { shop, cars, realEstate, marketplace }

extension AppVerticalX on AppVertical {
  Color get accent => switch (this) {
        AppVertical.shop => LaniOcean.primary,
        AppVertical.cars => LaniStorefront.cars,
        AppVertical.realEstate => LaniStorefront.realEstate,
        AppVertical.marketplace => LaniStorefront.marketplace,
      };

  Color get soft => switch (this) {
        AppVertical.shop => LaniOcean.primarySoft,
        AppVertical.cars => LaniStorefront.carsSoft,
        AppVertical.realEstate => LaniStorefront.realEstateSoft,
        AppVertical.marketplace => LaniStorefront.marketplaceSoft,
      };

  Color get wash => switch (this) {
        AppVertical.shop => LaniOcean.primarySoft,
        AppVertical.cars => LaniStorefront.carsSoft,
        AppVertical.realEstate => LaniStorefront.realEstateSoft,
        AppVertical.marketplace => LaniStorefront.marketplaceSoft,
      };

  bool get isShop => this == AppVertical.shop;

  bool get usesClassifiedNav => this != AppVertical.shop;

  String get storageKey => name;
}

class AppVerticalXParse {
  static AppVertical fromStorage(String? raw) {
    switch ((raw ?? '').trim()) {
      case 'cars':
        return AppVertical.cars;
      case 'realEstate':
        return AppVertical.realEstate;
      case 'marketplace':
        return AppVertical.marketplace;
      default:
        return AppVertical.shop;
    }
  }
}
