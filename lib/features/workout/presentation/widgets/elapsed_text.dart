// lib/features/workout/presentation/widgets/elapsed_text.dart
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/format.dart';

/// Durée écoulée depuis [startTs] (epoch s), rafraîchie chaque seconde.
class ElapsedText extends StatelessWidget {
  const ElapsedText({super.key, required this.startTs, this.prefix = '', this.style});

  final int startTs;
  final String prefix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: Stream<int>.periodic(const Duration(seconds: 1), (int i) => i),
      builder: (BuildContext context, AsyncSnapshot<int> _) {
        final Duration d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(startTs * 1000));
        return Text('$prefix${formatDuration(d.isNegative ? Duration.zero : d)}', style: style);
      },
    );
  }
}
