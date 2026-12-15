import 'package:flutter/material.dart';
import '../ui/a4u_theme.dart';

class _TermsSection {
  const _TermsSection(this.title, this.body);
  final String title;
  final String body;
}

class TermsConditionsScreen extends StatelessWidget {
  const TermsConditionsScreen({super.key});

  static const String termsText =
      "Welcome to Aptitude4us. By accessing this platform and engaging with any of its educational content, you acknowledge and agree to the following legally binding terms. All material provided within this platform—including but not limited to videos, audio recordings, presentation slides, written documents, illustrations, and any supporting digital or printed media—is the exclusive intellectual property of Aptitude4us and its contributors. These materials are protected under national and international copyright legislation, including the Copyright and Related Rights Act, 2000 of Ireland and The Copyright Act, 1957 (as amended) of India.\n\n"
      "This educational content is provided strictly for personal learning and professional development. Any attempt to download, copy, reproduce, screen-record, distribute, transmit, alter, adapt, translate, publicly display, or upload any part of the content to third-party platforms or social networks constitutes an infringement of copyright law. Sharing materials in any form, including via email, messaging services, cloud storage, or learning forums, without explicit, prior written consent from Aptitude4us is strictly prohibited.\n\n"
      "Such unauthorised actions are considered serious offences and may result in immediate revocation of access to all resources and services offered by Aptitude4us. Furthermore, violators may face civil and criminal liability. Under Section 140 to 146 of the Irish Copyright and Related Rights Act, 2000, and Sections 63 to 70 of the Indian Copyright Act, 1957, copyright infringement may lead to legal proceedings, substantial financial penalties, and, in certain cases, imprisonment.\n\n"
      "By proceeding to access and use this platform, you confirm your understanding of and commitment to upholding these copyright conditions. You agree to respect the creative and intellectual efforts that underpin the development of these educational resources. If you are uncertain about any aspect of acceptable usage or if you wish to obtain permission for specific purposes, we urge you to contact Aptitude4us directly.\n\n"
      "We thank you for your cooperation in safeguarding the integrity of our educational assets and for contributing to a culture of respect, responsibility, and legal compliance.";

  static const _sections = [
    _TermsSection(
      'Ownership',
      'All videos, audio recordings, presentation slides, written documents, illustrations and any other '
          'digital or printed media on this platform are the exclusive intellectual property of Aptitude4us '
          'and its contributors.',
    ),
    _TermsSection(
      'Personal use only',
      'This educational content is provided strictly for personal learning and professional development.',
    ),
    _TermsSection(
      'What isn’t allowed',
      'Any attempt to download, copy, reproduce, screen-record, distribute, transmit, alter, adapt, translate, '
          'publicly display, or upload any part of the content to third-party platforms or social networks is an '
          'infringement of copyright law. Sharing materials in any form — including email, messaging services, '
          'cloud storage or learning forums — without explicit, prior written consent from Aptitude4us is '
          'strictly prohibited.',
    ),
    _TermsSection(
      'Consequences',
      'Such unauthorised actions are serious offences and may result in immediate revocation of access to all '
          'resources and services offered by Aptitude4us. Violators may also face civil and criminal liability '
          'under Sections 140 to 146 of the Irish Copyright and Related Rights Act, 2000, and Sections 63 to 70 '
          'of the Indian Copyright Act, 1957.',
    ),
    _TermsSection(
      'Your commitment',
      'By proceeding to access and use this platform, you confirm your understanding of and commitment to '
          'upholding these copyright conditions. If you are uncertain about any aspect of acceptable usage or '
          'wish to obtain permission for specific purposes, please contact Aptitude4us directly.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: A4UColors.bg,
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            A4UBreadcrumbBar(
              onBack: () => Navigator.maybePop(context),
              trail: const ['Profile', 'Legal'],
            ),
            const SizedBox(height: 20),
            Text('Terms & conditions', style: A4UText.heading(28)),
            const SizedBox(height: 8),
            Text(
              'By using Aptitude4us and its educational content, you agree to the terms below.',
              style: A4UText.body(15, color: A4UColors.muted, height: 1.5),
            ),
            const SizedBox(height: 20),

            // Legal banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A4UColors.navy,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const A4UIconTile(
                    icon: Icons.shield_outlined,
                    size: 36,
                    radius: 12,
                    iconSize: 19,
                    background: A4UColors.teal,
                    foreground: A4UColors.tealInk,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'All content is protected by the Copyright and Related Rights Act, 2000 (Ireland) and '
                      'The Copyright Act, 1957 (India).',
                      style: A4UText.body(13, color: A4UColors.softOnDark, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            for (var i = 0; i < _sections.length; i++) ...[
              _SectionCard(number: i + 1, section: _sections[i]),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.number, required this.section});
  final int number;
  final _TermsSection section;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A4UColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              A4UIconTile(
                size: 28,
                radius: 9,
                background: A4UColors.tealSoft,
                child: Text(
                  '$number',
                  style: A4UText.heading(12,
                      weight: FontWeight.w800, color: A4UColors.tealText),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(section.title, style: A4UText.heading(16))),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            section.body,
            style: A4UText.body(14, color: A4UColors.body, height: 1.6),
          ),
        ],
      ),
    );
  }
}
