import 'package:json_annotation/json_annotation.dart';

part 'menu_model.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake)
class OptionChoice {
  final String id;
  final String groupId;
  final String name;
  final double price;
  final bool isAvailable;
  final int sortOrder;

  OptionChoice({
    required this.id,
    required this.groupId,
    required this.name,
    this.price = 0,
    this.isAvailable = true,
    this.sortOrder = 0,
  });

  factory OptionChoice.fromJson(Map<String, dynamic> json) =>
      _$OptionChoiceFromJson(json);
  Map<String, dynamic> toJson() => _$OptionChoiceToJson(this);
}

// createFactory: false — OptionGroup has a custom fromJson below, so the
// generated _$OptionGroupFromJson would be dead code.
@JsonSerializable(
    fieldRename: FieldRename.snake, explicitToJson: true, createFactory: false)
class OptionGroup {
  final String id;
  final String menuItemId;
  final String name;
  final bool isRequired;
  final int maxSelections;
  final int sortOrder;
  final List<OptionChoice> choices;

  OptionGroup({
    required this.id,
    required this.menuItemId,
    required this.name,
    this.isRequired = false,
    this.maxSelections = 1,
    this.sortOrder = 0,
    this.choices = const [],
  });

  /// Single-select means the user picks exactly one option (radio-style).
  bool get isSingleSelect => maxSelections == 1;

  factory OptionGroup.fromJson(Map<String, dynamic> json) {
    final choicesJson =
        json['menu_option_choices'] as List? ?? json['choices'] as List? ?? [];
    return OptionGroup(
      id: json['id'] as String,
      menuItemId: json['menu_item_id'] as String,
      name: json['name'] as String,
      isRequired: json['is_required'] as bool? ?? false,
      maxSelections: json['max_selections'] as int? ?? 1,
      sortOrder: json['sort_order'] as int? ?? 0,
      choices:
          choicesJson
              .map((c) => OptionChoice.fromJson(c as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    );
  }

  Map<String, dynamic> toJson() => _$OptionGroupToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MenuItemSide {
  final String id;
  final String menuItemId;
  final String name;
  final double price;
  final bool isAvailable;

  /// Type of add-on: 'side' (default — extras like fries, coleslaw) or
  /// 'drink' (beverages). Used to group choices in the customer UI.
  final String sideType;
  final DateTime createdAt;

  MenuItemSide({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.price,
    this.isAvailable = true,
    this.sideType = 'side',
    required this.createdAt,
  });

  factory MenuItemSide.fromJson(Map<String, dynamic> json) =>
      _$MenuItemSideFromJson(json);
  Map<String, dynamic> toJson() => _$MenuItemSideToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MenuItem {
  final String id;
  final String restaurantId;
  final String name;
  final String? description;
  final double price;
  // The restaurant's own price = what the driver pays in cash. The customer
  // [price] is derived = cost_price × (1 + markup%). Null for legacy items that
  // were priced customer-first. See [[project_driver_pay_restaurant_cost]].
  final double? costPrice;
  final String? imageUrl;
  final String category;
  final bool isAvailable;
  final double? discount;
  final double? hotBitePlusPrice; // optional HotBite+ member price
  final List<String>? tags;
  final int? preparationTime;
  final List<MenuItemSide>? sides;
  @JsonKey(includeFromJson: false, includeToJson: false)
  final List<OptionGroup> optionGroups;
  // Weekdays this item is available on (Postgres DOW: Sun=0..Sat=6). Empty = every
  // day. Parsed manually in fromJson so the .g.dart does not need regenerating.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final List<int> availableWeekdays;

  /// Whether this item is offered today. Empty weekdays = every day.
  /// Postgres DOW: Sun=0..Sat=6 (Dart weekday Mon=1..Sun=7 → % 7 gives that).
  bool get isAvailableToday =>
      availableWeekdays.isEmpty ||
      availableWeekdays.contains(DateTime.now().weekday % 7);

  final String? unit; // e.g. 'lb', 'kg', 'each', 'pack'
  final String? brand;
  final String? weight; // e.g. '16 oz', '500g'
  final bool inStock;
  final int maxQuantity;
  final String productType; // 'food' or 'grocery'
  final DateTime createdAt;
  final DateTime? updatedAt;

  MenuItem({
    required this.id,
    required this.restaurantId,
    required this.name,
    this.description,
    required this.price,
    this.costPrice,
    this.imageUrl,
    required this.category,
    this.isAvailable = true,
    this.discount,
    this.hotBitePlusPrice,
    this.tags,
    this.preparationTime,
    this.sides,
    this.optionGroups = const [],
    this.availableWeekdays = const [],
    this.unit,
    this.brand,
    this.weight,
    this.inStock = true,
    this.maxQuantity = 99,
    this.productType = 'food',
    required this.createdAt,
    this.updatedAt,
  });

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    final item = _$MenuItemFromJson(json);
    final groupsJson = json['menu_option_groups'] as List? ?? [];
    final groups =
        groupsJson
            .map((g) => OptionGroup.fromJson(g as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final weekdays =
        (json['available_weekdays'] as List?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        const <int>[];
    return item.copyWith(optionGroups: groups, availableWeekdays: weekdays);
  }

  Map<String, dynamic> toJson() => _$MenuItemToJson(this);

  bool get hasOptions => optionGroups.isNotEmpty;

  MenuItem copyWith({
    String? id,
    String? restaurantId,
    String? name,
    String? description,
    double? price,
    String? imageUrl,
    String? category,
    bool? isAvailable,
    double? discount,
    double? hotBitePlusPrice,
    List<String>? tags,
    int? preparationTime,
    List<MenuItemSide>? sides,
    List<OptionGroup>? optionGroups,
    List<int>? availableWeekdays,
    String? unit,
    String? brand,
    String? weight,
    bool? inStock,
    int? maxQuantity,
    String? productType,
    DateTime? createdAt,
    DateTime? updatedAt,
    double? costPrice,
  }) {
    return MenuItem(
      id: id ?? this.id,
      restaurantId: restaurantId ?? this.restaurantId,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      costPrice: costPrice ?? this.costPrice,
      hotBitePlusPrice: hotBitePlusPrice ?? this.hotBitePlusPrice,
      imageUrl: imageUrl ?? this.imageUrl,
      category: category ?? this.category,
      isAvailable: isAvailable ?? this.isAvailable,
      discount: discount ?? this.discount,
      tags: tags ?? this.tags,
      preparationTime: preparationTime ?? this.preparationTime,
      sides: sides ?? this.sides,
      optionGroups: optionGroups ?? this.optionGroups,
      availableWeekdays: availableWeekdays ?? this.availableWeekdays,
      unit: unit ?? this.unit,
      brand: brand ?? this.brand,
      weight: weight ?? this.weight,
      inStock: inStock ?? this.inStock,
      maxQuantity: maxQuantity ?? this.maxQuantity,
      productType: productType ?? this.productType,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  double get discountedPrice {
    if (discount == null || discount == 0) return price;
    return price - (price * discount! / 100);
  }

  /// Whether this item has a genuine HotBite+ member price. `hotBitePlusPrice`
  /// is the STORE member price (what the store agrees to receive).
  bool get hasMemberPrice =>
      hotBitePlusPrice != null &&
      hotBitePlusPrice! > 0 &&
      hotBitePlusPrice! < discountedPrice;

  // ── Shared Member Savings (mirrors SQL hotbite_member_split, integer JMD) ──
  // available = regular - store_member; customer_saving = floor(available/2);
  // the member pays regular - customer_saving (= store_member + HotBite's share).
  int get _availableSaving =>
      hasMemberPrice ? (discountedPrice.round() - hotBitePlusPrice!.round()) : 0;

  /// The member's personal saving on this item (half the available saving).
  double get memberSaving => (_availableSaving / 2).floor().toDouble();

  /// The price an active member actually SEES and PAYS (store member price +
  /// HotBite's share) — NOT the store's payout price.
  double get memberPrice =>
      hasMemberPrice ? (discountedPrice.round() - memberSaving) : discountedPrice;

  /// Price the given customer actually pays: the shared-savings member price for
  /// active HotBite+ members, otherwise the normal (discounted) price.
  double priceForMember(bool isMember) =>
      isMember ? memberPrice : discountedPrice;
}
