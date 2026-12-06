import 'package:flutter/material.dart';

enum PipelineStage {
  newVisit('New Visit', Icons.local_shipping_outlined, Color(0xFF2563EB)),
  demoShown('Demo Shown', Icons.play_circle_outline, Color(0xFF7C3AED)),
  proposalSent('Proposal Sent', Icons.description_outlined, Color(0xFF0891B2)),
  negotiation('Negotiation', Icons.handshake_outlined, Color(0xFFD97706)),
  won('Subscribed (Won)', Icons.emoji_events_outlined, Color(0xFF15803D)),
  notInterested('Not Interested', Icons.cancel_outlined, Color(0xFFB91C1C));

  final String label;
  final IconData icon;
  final Color color;

  const PipelineStage(this.label, this.icon, this.color);

  static PipelineStage fromString(String value) {
    for (final stage in PipelineStage.values) {
      if (stage.label == value) return stage;
    }
    return PipelineStage.newVisit;
  }

  static List<PipelineStage> get activeFlow => [
        PipelineStage.newVisit,
        PipelineStage.demoShown,
        PipelineStage.proposalSent,
        PipelineStage.negotiation,
        PipelineStage.won,
      ];

  int get indexInFlow => activeFlow.indexOf(this);
}
