import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'popups.dart';

/// The five yamas of Patanjali's Yoga Sutras (2.30), the restraints that open the eight limbs.
const yamas = [
  (value: 'ahimsa', title: 'Ahimsa', text: 'Non-violence: harming no living being, in deed, in word, or in thought.'),
  (value: 'satya', title: 'Satya', text: 'Truthfulness: speech and thought that keep to what is, and do no harm.'),
  (value: 'asteya', title: 'Asteya', text: 'Non-stealing: taking nothing, not even credit, that is not freely given.'),
  (value: 'brahmacharya', title: 'Brahmacharya', text: 'Restraint of the senses, so that their strength goes to the highest.'),
  (value: 'aparigraha', title: 'Aparigraha', text: 'Non-grasping: holding on to no more than this life truly needs.'),
];

/// Questions and answers on the Upanishads and the Gita.
const questions = [
  (value: 'dharma', question: 'What does dharma mean?', answer: 'From the root dhṛ, to hold: what holds the world together, and so one’s own duty within it.'),
  (
    value: 'paths',
    question: 'What are the three paths of the Gita?',
    answer: 'Karma yoga, the path of selfless action; bhakti yoga, the path of devotion; and jnana yoga, the path of knowledge.',
  ),
  (
    value: 'moksha',
    question: 'What is moksha?',
    answer: 'Liberation from samsara, the round of birth and death: the last of the four aims of life, after dharma, artha and kama.',
  ),
  (value: 'tat', question: 'What does tat tvam asi say?', answer: '“Thou art that”: the self within is one with Brahman. Chandogya Upanishad 6.8.7.'),
];

/// The Accordion demos as the site lays them out (glass-accordion-basic/tiles.tsx), with our own
/// words. Pills: a 576 × 544 box, the up and down buttons beside the list and the close button in
/// its top corner. ACC=tiles: a 448 px block of tiles, 40 px in and 60 down (the site's crop).
class AccordionScene extends StatelessWidget {
  const AccordionScene({super.key, this.kind = const String.fromEnvironment('ACC')});

  /// `tiles`, or the pills.
  final String kind;

  static Widget pills({double width = 576, double height = 544}) => GlassAccordion(
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: DemoGrid(centre: Offset(width / 2, height / 2), cols: 15, rows: 13, child: const SizedBox.expand()),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  spacing: 24,
                  children: [
                    const Column(mainAxisSize: MainAxisSize.min, spacing: 20, children: [GlassAccordionPrevious(semanticLabel: 'Previous yama'), GlassAccordionNext(semanticLabel: 'Next yama')]),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: GlassAccordionList(
                          semanticLabel: 'The five yamas of the Yoga Sutras',
                          items: [
                            for (final y in yamas)
                              GlassAccordionItem(
                                value: y.value,
                                trigger: Text(y.title),
                                content: Text.rich(TextSpan(children: [TextSpan(text: '${y.title}. ', style: const TextStyle(fontWeight: FontWeight.w500)), TextSpan(text: y.text)])),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const PositionedDirectional(end: 16, top: 16, child: GlassAccordionClose()),
            ],
          ),
        ),
      );

  static Widget tiles({double width = 448}) => SizedBox(
        width: width,
        child: GlassAccordion(
          variant: GlassAccordionVariant.tiles,
          initialValue: const ['dharma'],
          child: GlassAccordionList(
            items: [for (final q in questions) GlassAccordionItem(value: q.value, trigger: Text(q.question), content: Text(q.answer))],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (kind == 'tiles') {
      return Stage(
        child: SizedBox(
          width: 528,
          height: 464,
          child: DemoGrid(
            centre: const Offset(264, 192),
            cols: 13,
            rows: 11,
            // The demo's 480 px box, the block centred in it: it rises as a tile opens.
            child: Stack(clipBehavior: Clip.none, children: [Positioned(left: 40, top: -48, width: 448, height: 480, child: Center(child: tiles()))]),
          ),
        ),
      );
    }
    return Stage(child: pills());
  }
}
