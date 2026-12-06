enum PipelineStage {
  newVisit('New Visit'),
  demoShown('Demo Shown'),
  proposalSent('Proposal Sent'),
  negotiation('Negotiation'),
  won('Subscribed (Won)'),
  notInterested('Not Interested');

  final String label;
  const PipelineStage(this.label);

  static PipelineStage fromString(String val) =>
      PipelineStage.values.firstWhere((e) => e.label == val, orElse: () => PipelineStage.newVisit);
}
