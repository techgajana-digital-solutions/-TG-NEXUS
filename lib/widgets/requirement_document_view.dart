import 'package:flutter/material.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/tg_logo.dart';

class RequirementDocumentView extends StatelessWidget {
  const RequirementDocumentView({
    super.key,
    required this.requirement,
    required this.statusLabel,
    required this.statusColor,
  });

  final RequirementRecord requirement;
  final String statusLabel;
  final Color statusColor;

  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _gold = Color(0xFFB48436);
  static const _border = Color(0xFFE5E7EB);
  static const _cardBg = Color(0xFFF9FAFB);

  List<String> get _points => requirement.description
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final scopeLines = requirement.scope
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return Container(
      width: 680,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x120F172A),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Brand Header (matching Quotation & Invoice)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TgLogo(size: 48, borderRadius: 8),
                  SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TechGajana Private Limited',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Thiruvalluvar street, Near MGR statue, Villianur, Puducherry - 605110',
                        style: TextStyle(fontSize: 10.5, color: _muted),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'CIN: U62099PY2026PT009675  •  Contact : 9486361101',
                        style: TextStyle(fontSize: 10.5, color: _muted),
                      ),
                    ],
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'REQUIREMENT',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  StatusBadge(label: statusLabel, color: statusColor),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: _border, height: 1),
          const SizedBox(height: 16),

          // Title & Metadata Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  requirement.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 20,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Client: ${requirement.clientName}'
                      '${requirement.companyName.isNotEmpty ? ' (${requirement.companyName})' : ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    if (requirement.clientPhone.isNotEmpty)
                      Text(
                        'Phone: ${requirement.clientPhone}',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    if (requirement.clientEmail.isNotEmpty)
                      Text(
                        'Email: ${requirement.clientEmail}',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    if (requirement.createdByName.isNotEmpty)
                      Text(
                        'Submitted By: ${requirement.createdByName}',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    if (requirement.createdAt != null)
                      Text(
                        'Date: ${AppFormatters.date(requirement.createdAt!)}',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    if ((requirement.projectName ?? '').isNotEmpty)
                      Text(
                        'Project: ${requirement.projectName}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Requirement Points
          _sectionHeader('REQUIREMENT POINTS'),
          const SizedBox(height: 10),
          if (points.isEmpty)
            const Text(
              '—',
              style: TextStyle(fontSize: 13, color: _muted),
            )
          else
            for (var i = 0; i < points.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF926829),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          points[i],
                          style: const TextStyle(
                            fontSize: 13,
                            color: _ink,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

          const SizedBox(height: 16),
          _sectionHeader('EXPECTED SCOPE / MODULES'),
          const SizedBox(height: 8),
          if (scopeLines.isEmpty)
            const Text(
              '—',
              style: TextStyle(fontSize: 13, color: _muted),
            )
          else
            for (final line in scopeLines)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '• ',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _gold,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        line,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _ink,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Row(
      children: [
        Container(width: 3, height: 14, color: _gold),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: _ink,
          ),
        ),
      ],
    );
  }
}
