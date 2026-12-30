import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Icons drawn for this app: label and outline on a 24 by 24 grid.
const _drawnIcons = <String, (String, String)>{
  'basket': (
    'Shopping basket',
    'M3 9h18l-1.800 10a2 2 0 0 1-2 1.600H6.800a2 2 0 0 1-2-1.600zM8 9l3-5.500M16 9l-3-5.500M9.500 13v4M14.500 13v4'
  ),
  'home': (
    'House',
    'M4 11l8-7 8 7M6 9.500V20h12V9.500M10 20v-6h4v6'
  ),
  'bus': (
    'Bus',
    'M6 4h12a2 2 0 0 1 2 2v11H4V6a2 2 0 0 1 2-2zM4 11h16M7 17v3M17 17v3M7.500 14h.01M16.500 14h.01'
  ),
  'meal': (
    'Fork and knife',
    'M7 3v7M4.500 3v4a2.500 2.500 0 0 0 5 0V3M7 10v11M17 21v-7h-3c0-6 1-9.500 3-11z'
  ),
  'power': (
    'Lightning bolt',
    'M13 3L5 13.500h6L10 21l9-11h-6.500z'
  ),
  'health': (
    'Heart',
    'M12 20S4 15 4 9.200A4.200 4.200 0 0 1 12 7a4.200 4.200 0 0 1 8 2.200C20 15 12 20 12 20z'
  ),
  'ticket': (
    'Ticket',
    'M3 7h18v3.500a1.700 1.700 0 0 0 0 3.400V17H3v-3.100a1.700 1.700 0 0 0 0-3.400zM14 7v2M14 11v2M14 15v2'
  ),
  'book': (
    'Open book',
    'M12 6.500C10 5 7 4.500 3.500 4.700V18c3.500-.2 6.500.3 8.500 2 2-1.700 5-2.200 8.500-2V4.700C17 4.500 14 5 12 6.500zM12 6.500V20'
  ),
  'shirt': (
    'Shirt',
    'M8.500 4L3 7l2 4 2-1v10h10V10l2 1 2-4-5.500-3a3.500 3.500 0 0 1-7 0z'
  ),
  'phone': (
    'Phone',
    'M8.500 3h7A1.500 1.500 0 0 1 17 4.500v15a1.500 1.500 0 0 1-1.500 1.500h-7A1.500 1.500 0 0 1 7 19.500v-15A1.500 1.500 0 0 1 8.500 3zM11 18h2'
  ),
  'paw': (
    'Paw',
    'M12 12c-3 0-5 2.500-5 5 0 2 1.500 3 3 2.500a6 6 0 0 1 4 0c1.500.5 3-.5 3-2.500 0-2.500-2-5-5-5zM6 8.500v1.500M9.500 4.500V7M14.500 4.500V7M18 8.500v1.500'
  ),
  'gift': (
    'Gift',
    'M4.500 11v9h15v-9M3 7.500h18V11H3zM12 7.500V20M12 7.500C9 7.500 7 6.500 7 5s3-2.500 5 2.500c2-5 5-4 5-2.500s-2 2.500-5 2.500z'
  ),
  'plane': (
    'Paper plane',
    'M3 12.500L21 4l-6 17-3.500-6.500zM11.500 14.500L21 4'
  ),
  'fuel': (
    'Fuel pump',
    'M5 21V5.500A1.500 1.500 0 0 1 6.500 4h6A1.500 1.500 0 0 1 14 5.500V21M3.500 21h12M5 10.500h9M14 13h1.500a1.500 1.500 0 0 1 1.500 1.500V17a1.700 1.700 0 0 0 3.500 0V9l-3-3'
  ),
  'coin': (
    'Coin',
    'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7.500l1.300 3 3.200.3-2.400 2.100.7 3.200-2.800-1.700-2.800 1.700.7-3.200-2.400-2.100 3.200-.3z'
  ),
  'box': (
    'Box',
    'M4 8l8-4.500L20 8v8.500L12 21l-8-4.500zM4 8l8 4.500L20 8M12 12.500V21'
  ),
  'people': (
    'People',
    'M9 11a3.500 3.500 0 1 0 0-7 3.500 3.500 0 0 0 0 7zM2.500 20c0-4 3-6 6.500-6s6.500 2 6.500 6M16 4.500a3.200 3.200 0 0 1 0 6M18 14.500c2.200.8 3.500 2.700 3.500 5.500'
  ),
  'horn': (
    'Megaphone',
    'M4 10v4h3l9 5V5l-9 5zM8 14.500V20h3v-4M19 9.500a3.500 3.500 0 0 1 0 5'
  ),
  'laptop': (
    'Laptop',
    'M5.500 5h13v10h-13zM5.500 15l-3 4h19l-3-4'
  ),
  'wrench': (
    'Wrench',
    'M20 7.500a5 5 0 0 1-6.700 4.700L7 18.500a2.100 2.100 0 0 1-3-3l6.300-6.300A5 5 0 0 1 16.500 3L14 5.500l.5 3 3 .5z'
  ),
  'receipt': (
    'Receipt',
    'M6 3v18l2-1.500 2 1.500 2-1.500 2 1.500 2-1.500 2 1.500V3zM9.500 8h5M9.500 12h5'
  ),
  'shop': (
    'Shop front',
    'M5 12.500V20h14v-7.500M3 9.500L5 4h14l2 5.500a3 3 0 0 1-6 0 3 3 0 0 1-6 0 3 3 0 0 1-6 0zM10 20v-4.500h4V20'
  ),
  'cup': (
    'Cup',
    'M5 9h12v6a5 5 0 0 1-5 5h-2a5 5 0 0 1-5-5zM17 10.500h1a2.500 2.500 0 0 1 0 5h-1M9 3v3M13 3v3'
  ),
  'gym': (
    'Dumbbell',
    'M7 7v10M17 7v10M4 9.500v5M20 9.500v5M7 12h10'
  ),
  'carrot': (
    'Carrot, vegetables',
    'M14.500 9.500c-1.500-1.500-4-1.300-5.200.6L3.500 20.500l10.400-5.800c1.900-1.200 2.100-3.700.6-5.200zM14.500 9.500L20 4M14.500 9.500l.3-5.500M14.500 9.500l5.500-.3M9 13l1.700 1.700'
  ),
  'apple': (
    'Apple, fruit',
    'M12 8c-1.500-1-3-1.300-4.500-.7C5 8.300 4.200 11 4.800 14c.6 3.300 2.700 6.500 4.900 6.500.9 0 1.400-.5 2.300-.5s1.400.5 2.300.5c2.200 0 4.300-3.200 4.900-6.500.6-3-.2-5.700-2.700-6.700-1.500-.6-3-.3-4.500.7zM12 8c0-2 .8-3.800 3-5'
  ),
  'banana': (
    'Banana',
    'M4.500 4c.5 8 6 13 14.500 12.500l1.500 2C19 20.500 17 21 14.500 21 7.500 21 2.500 13.500 3 4.500z'
  ),
  'coconut': (
    'Coconut',
    'M3.500 10c0-2.500 3.800-4.500 8.500-4.500s8.500 2 8.500 4.500-3.800 4.500-8.500 4.500S3.500 12.500 3.500 10zM3.500 10c0 6 3.500 10.500 8.500 10.500S20.500 16 20.500 10M7 10c0-1 2.200-2 5-2s5 1 5 2-2.200 2-5 2-5-1-5-2z'
  ),
  'chilli': (
    'Chilli, spices',
    'M16 7c2.500 0 3.500 1.500 3.500 3.500C19.500 16 13 20.500 4 20c6-2 8-5.500 8.500-10 .2-2 1.500-3 3.500-3zM16 7c0-1.500.7-3 2.500-3.500'
  ),
  'fish': (
    'Fish',
    'M3 12c3-4.500 6.500-6 10-5.500 2 .3 3.500 2 4.500 4L21 7.500v9l-3.500-3c-1 2-2.500 3.700-4.500 4C9.500 18 6 16.500 3 12zM7.500 11.300h.01M11.500 9.500c1 1.500 1 3.500 0 5'
  ),
  'meat': (
    'Meat',
    'M13 4c4.500 0 8 2.800 8 6.500 0 3-2.300 4.300-5 5-2.500.6-3 4.500-7 4.500-3.500 0-6-2.500-6-6C3 8.500 7.500 4 13 4zM14 8a2.200 2.200 0 1 0 0 4.400A2.200 2.200 0 0 0 14 8zM6.500 14c.3 1.500 1.200 2.500 2.700 2.500'
  ),
  'chicken': (
    'Chicken',
    'M14.500 3.500c-4 0-7.500 3.500-7.500 7.500 0 1.500.4 2.600 1 3.500L9.500 16c.9.6 2 1 3.500 1 4 0 7.500-3.500 7.500-7.500 0-3.500-2.500-6-6-6zM8.700 15.300l-3 3M5.700 18.300a1.600 1.600 0 1 0-1.900 1.900 1.600 1.600 0 1 0 1.900-1.900z'
  ),
  'milk': (
    'Milk',
    'M9.500 3h5v3.500l2 3.500v10a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1V10l2-3.500zM7.500 13.500h9'
  ),
  'cheese': (
    'Cheese',
    'M3 12.500L14.500 5c3.800 0 6.500 3 6.500 7.500V19H3zM3 12.500h18M8 16h.01M14 15.500h.01'
  ),
};

/// Icons from the Material set: label and glyph. Categories store the key, so
/// never rename or remove one.
const _materialIcons = <String, (String, IconData)>{
  'pizza': ('Pizza', Icons.local_pizza_outlined),
  'bread': ('Bakery', Icons.bakery_dining_outlined),
  'icecream': ('Ice cream', Icons.icecream_outlined),
  'burger': ('Fast food', Icons.fastfood_outlined),
  'drink': ('Drink', Icons.local_bar_outlined),
  'chair': ('Furniture', Icons.chair_outlined),
  'bed': ('Bed', Icons.bed_outlined),
  'water': ('Water', Icons.water_drop_outlined),
  'wifi': ('Internet', Icons.wifi),
  'gas': ('Gas', Icons.local_fire_department_outlined),
  'cleaning': ('Cleaning', Icons.cleaning_services_outlined),
  'garden': ('Garden', Icons.yard_outlined),
  'laundry': ('Laundry', Icons.local_laundry_service_outlined),
  'tv': ('Television', Icons.tv),
  'car': ('Car', Icons.directions_car_outlined),
  'motorbike': ('Motorbike', Icons.two_wheeler_outlined),
  'train': ('Train', Icons.train_outlined),
  'taxi': ('Taxi', Icons.local_taxi_outlined),
  'bicycle': ('Bicycle', Icons.directions_bike),
  'parking': ('Parking', Icons.local_parking),
  'luggage': ('Luggage', Icons.luggage_outlined),
  'hotel': ('Hotel', Icons.apartment),
  'doctor': ('Doctor', Icons.medical_services_outlined),
  'medicine': ('Medicine', Icons.medication_outlined),
  'spa': ('Spa', Icons.spa_outlined),
  'haircut': ('Haircut', Icons.content_cut),
  'baby': ('Baby', Icons.child_care),
  'family': ('Family', Icons.family_restroom),
  'jewellery': ('Jewellery', Icons.diamond_outlined),
  'school': ('School', Icons.school_outlined),
  'film': ('Film', Icons.movie_outlined),
  'music': ('Music', Icons.music_note_outlined),
  'games': ('Games', Icons.sports_esports_outlined),
  'sport': ('Sport', Icons.sports_soccer_outlined),
  'beach': ('Beach', Icons.beach_access_outlined),
  'camera': ('Camera', Icons.camera_alt_outlined),
  'party': ('Party', Icons.celebration_outlined),
  'charity': ('Charity', Icons.volunteer_activism_outlined),
  'temple': ('Temple', Icons.temple_buddhist_outlined),
  'savings': ('Savings', Icons.savings_outlined),
  'card': ('Bank card', Icons.credit_card),
  'bank': ('Bank', Icons.account_balance_outlined),
  'cash': ('Cash', Icons.payments_outlined),
  'invest': ('Investment', Icons.trending_up),
  'insurance': ('Insurance', Icons.shield_outlined),
  'percent': ('Tax or interest', Icons.percent),
  'delivery': ('Delivery', Icons.local_shipping_outlined),
  'factory': ('Factory', Icons.factory_outlined),
  'handshake': ('Handshake', Icons.handshake_outlined),
  'printer': ('Printer', Icons.print_outlined),
  'farm': ('Farm', Icons.agriculture_outlined),
  'building': ('Building work', Icons.construction),
  'badge': ('Staff badge', Icons.badge_outlined),
  'web': ('Website', Icons.public),
  'cloud': ('Cloud service', Icons.cloud_outlined),
  'legal': ('Legal', Icons.gavel),
  'key': ('Key', Icons.key_outlined),
  'desk': ('Office', Icons.desk_outlined),
  'egg': ('Egg', Icons.egg_outlined),
  'rice': ('Rice', Icons.rice_bowl_outlined),
  'noodles': ('Noodles', Icons.ramen_dining_outlined),
  'seafood': ('Seafood', Icons.set_meal_outlined),
  'grill': ('Grill', Icons.outdoor_grill_outlined),
  'leaf': ('Leafy greens', Icons.eco_outlined),
  'cake': ('Cake', Icons.cake_outlined),
  'cookie': ('Snacks', Icons.cookie_outlined),
  'cart': ('Shopping trolley', Icons.shopping_cart_outlined),
  'gold': ('Gold', Icons.toll_outlined),
  'fund': ('Fund', Icons.pie_chart_outline),
  'stocks': ('Stocks', Icons.candlestick_chart_outlined),
  'property': ('Property', Icons.real_estate_agent_outlined),
};

/// Every icon a category can have, in the groups shown when choosing one.
const categoryIconGroups = <String, List<String>>{
  'Food and drink': [
    'basket', 'cart', 'carrot', 'leaf', 'apple', 'banana', 'coconut', //
    'chilli', 'fish', 'seafood', 'meat', 'chicken', 'egg', 'milk', 'cheese',
    'rice', 'noodles', 'bread', 'meal', 'grill', 'pizza', 'burger', 'cookie',
    'cake', 'icecream', 'cup', 'drink',
  ],
  'Home': [
    'home', 'power', 'water', 'gas', 'wifi', 'phone', 'tv', 'chair', 'bed', //
    'laundry', 'cleaning', 'garden', 'wrench', 'key', 'paw',
  ],
  'Transport and travel': [
    'bus', 'car', 'motorbike', 'train', 'taxi', 'bicycle', 'fuel', 'parking', //
    'plane', 'luggage', 'hotel', 'beach',
  ],
  'Health and family': [
    'health', 'doctor', 'medicine', 'gym', 'spa', 'haircut', 'baby', 'family', //
    'shirt', 'jewellery', 'school', 'book',
  ],
  'Fun and giving': [
    'ticket', 'film', 'music', 'games', 'sport', 'camera', 'party', 'gift', //
    'charity', 'temple',
  ],
  'Money': [
    'coin', 'cash', 'card', 'bank', 'savings', 'invest', 'insurance', 'percent', //
    'receipt', 'gold', 'fund', 'stocks', 'property',
  ],
  'Work': [
    'shop', 'box', 'people', 'badge', 'horn', 'laptop', 'desk', 'printer', //
    'web', 'cloud', 'delivery', 'factory', 'building', 'farm', 'handshake',
    'legal',
  ],
};

String iconLabel(String key) =>
    _drawnIcons[key]?.$1 ?? _materialIcons[key]!.$1;

class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.name, {super.key, this.size = 24, this.color});
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? DefaultTextStyle.of(context).style.color!;
    if (_materialIcons[name] case (_, final glyph)?) {
      return ExcludeSemantics(child: Icon(glyph, size: size, color: color));
    }
    return ExcludeSemantics(
      child: SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        '<path d="${_drawnIcons[name]?.$2 ?? ''}" fill="none" stroke="#000" '
        'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
    );
  }
}
