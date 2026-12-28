import 'models.dart';

/// Suggested categories for a new profile: name, icon and colour. All start
/// with no budget, and the user can edit or remove each one.
const starterCategories = <ProfileKind, List<(String, String, int)>>{
  ProfileKind.personal: [
    ('Groceries', 'basket', 2),
    ('Rent', 'home', 4),
    ('Transport', 'bus', 3),
    ('Eating out', 'meal', 0),
    ('Utilities', 'power', 1),
    ('Health', 'health', 6),
    ('Fun', 'ticket', 5),
  ],
  ProfileKind.business: [
    ('Stock', 'box', 4),
    ('Wages', 'people', 5),
    ('Rent', 'shop', 2),
    ('Transport', 'fuel', 3),
    ('Marketing', 'horn', 0),
    ('Utilities', 'power', 1),
  ],
};
