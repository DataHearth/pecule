import '../core/search.dart';
import '../data/database.dart';
import 'budget_math.dart';

/// The categories of [budget] whose name matches [query], by group and
/// without the payments of the cards, which nothing is filed under. A group
/// where none matches is left out.
List<({GroupRow group, List<CategoryBudget> lines})> searchCategories(
  BudgetMonth budget,
  String query,
) => [
  for (final group in budget.groups)
    if ([
          for (final line in group.categories)
            if (!line.isCard && matchesSearch(line.category.name, query)) line,
        ]
        case final lines when lines.isNotEmpty)
      (group: group.group, lines: lines),
];
