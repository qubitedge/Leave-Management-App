import 'package:flutter/material.dart';

import '../models/leave_application.dart';
import '../theme.dart';

/// Icon and words together, so the status never depends on colour alone.
class LeaveStatus extends StatelessWidget {
  final LeaveApplication app;
  const LeaveStatus(this.app, {super.key});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = app.isPending
        ? (Icons.schedule_rounded, Brand.waiting)
        : app.isRejected
            ? (Icons.cancel_rounded, Brand.rose)
            : (Icons.check_circle_rounded, Brand.approved);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(app.statusText, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
      ],
    );
  }
}

/// Why a request was rejected
class RejectionReason extends StatelessWidget {
  final String reason;
  const RejectionReason(this.reason, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        width: double.infinity,
        decoration: BoxDecoration(color: const Color(0xFFFCEFF2), borderRadius: BorderRadius.circular(10)),
        child: Text('Reason: $reason'),
      );
}
