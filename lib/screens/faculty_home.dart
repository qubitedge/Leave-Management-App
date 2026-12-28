import 'package:flutter/material.dart';

import '../widgets/header_card.dart';
import '../widgets/my_leave.dart';

class FacultyHome extends StatelessWidget {
  const FacultyHome({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(appBar: HeaderCard.me(), body: const MyLeave());
}
