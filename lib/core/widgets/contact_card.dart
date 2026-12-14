// The one place that shows someone's phone number: the number, then two equal buttons, اتصال and واتساب.
// Screens decide when a number may be shown (an order after the seller confirms, by firestore.rules);
// this card only formats and dials it, so a change here reaches every screen.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/phone.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';

/// WhatsApp's dark teal (7:1 on the button's light fill) for the logo and label: the bright brand green
/// (#25D366) is only 2:1 on white, too faint for older eyes, so it is used for the fill.
const whatsappInk = Color(0xFF075E54);
const whatsappFill = Color(0xFFD9F7E5); // #25D366 at about 17% on white

class ContactCard extends StatefulWidget {
  const ContactCard(
      {super.key, required this.name, required this.phone, required this.message, this.unavailable, this.uid});

  /// Whose number it is: "رقم {name}", with the "موثّق" badge when [uid] is verified.
  final String name;
  final String? uid;

  /// The number as stored (+20…). Missing or unreadable turns both buttons off and shows [unavailable].
  final String? phone;

  /// Typed into the WhatsApp chat, so the other side knows what it is about (see [contactMessage]).
  final String message;
  final String? unavailable;

  @override
  State<ContactCard> createState() => _ContactCardState();
}

class _ContactCardState extends State<ContactCard> {
  var _opening = false; // a second tap while the phone switches apps does nothing

  Future<bool> _open(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication).catchError((Object _) => false);

  Future<void> _run(Future<void> Function() open) async {
    if (_opening) return;
    Haptic.tap();
    _opening = true;
    try {
      await open();
    } finally {
      _opening = false;
    }
  }

  Future<void> _call(String digits) async {
    if (!await _open(callUri(digits)) && mounted) {
      showInfo(context, 'لا يمكن الاتصال من هذا الجهاز. اتصل بالرقم ${localPhone(digits)} من هاتفك.');
    }
  }

  /// The WhatsApp app first; without it, wa.me in the browser (WhatsApp Web, or a page to install it).
  Future<void> _whatsapp(String digits) async {
    if (!kIsWeb && await _open(whatsappAppUri(digits, widget.message))) return;
    if (await _open(whatsappWebUri(digits, widget.message))) return;
    if (mounted) showInfo(context, 'تطبيق واتساب غير مثبت على هاتفك');
  }

  @override
  Widget build(BuildContext context) {
    final digits = intlDigits(widget.phone);
    final on = digits != null;
    Widget button(Widget icon, String label, Color ink, Color fill, Future<void> Function(String) action) => PressScale(
          enabled: on,
          child: OutlinedButton.icon(
            onPressed: on ? () => _run(() => action(digits)) : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              backgroundColor: fill,
              disabledForegroundColor: C.muted,
              disabledBackgroundColor: C.pressed,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            ),
            icon: icon,
            label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CompanyName(widget.uid, 'رقم ${widget.name}', style: tt(context).bodyMedium),
        if (on)
          Text(localPhone(widget.phone),
              style: tt(context).headlineSmall, textDirection: TextDirection.ltr, textAlign: TextAlign.end)
        else
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(widget.unavailable ?? 'رقم الهاتف غير متاح', style: tt(context).bodyMedium?.copyWith(color: C.muted)),
          ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: button(const Icon(Symbols.call_rounded, fill: 1, size: 24), 'اتصال', C.green, C.greenBg, _call)),
          const SizedBox(width: 12),
          Expanded(
            child: button(
                const FaIcon(FontAwesomeIcons.whatsapp, size: 24), 'واتساب', whatsappInk, whatsappFill, _whatsapp),
          ),
        ]),
      ]),
    );
  }
}
