import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// Strips simple HTML tags and basic entities for plain-text fallback
/// rendering (question statements, chat deltas that contain markup).
String stripSimpleHtml(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(r'$$', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _Segment {
  const _Segment(this.text, {required this.isMath, required this.display});

  final String text;
  final bool isMath;
  final bool display;
}

/// One-tokenised LaTeX + plain-text renderer (NFR-3).
///
/// Splits [content] on `$$...$$` (display) then `$...$` (inline) delimiters
/// and renders alternating [Text] and [Math.tex] widgets in a [Wrap].
/// Malformed TeX falls back to plain text via [Math.tex]'s error builder.
class LatexRenderer extends StatelessWidget {
  const LatexRenderer({super.key, required this.content, this.style});

  final String content;
  final TextStyle? style;

  static List<_Segment> tokenize(String content) {
    final segments = <_Segment>[];
    if (content.isEmpty) return segments;

    // Display math first: $$...$$
    final displayRe = RegExp(r'\$\$([\s\S]*?)\$\$');
    var rest = content;
    var match = displayRe.firstMatch(rest);
    while (match != null) {
      final before = rest.substring(0, match.start);
      segments.addAll(_inlineSegments(before));
      segments.add(_Segment(match.group(1)!.trim(), isMath: true, display: true));
      rest = rest.substring(match.end);
      match = displayRe.firstMatch(rest);
    }
    segments.addAll(_inlineSegments(rest));
    return segments;
  }

  static List<_Segment> _inlineSegments(String text) {
    final out = <_Segment>[];
    final inlineRe = RegExp(r'\$([^$\n]+?)\$');
    var rest = text;
    var match = inlineRe.firstMatch(rest);
    while (match != null) {
      if (match.start > 0) {
        out.add(_Segment(stripSimpleHtml(rest.substring(0, match.start)),
            isMath: false, display: false));
      }
      out.add(_Segment(match.group(1)!.trim(), isMath: true, display: false));
      rest = rest.substring(match.end);
      match = inlineRe.firstMatch(rest);
    }
    if (rest.isNotEmpty) {
      out.add(_Segment(stripSimpleHtml(rest), isMath: false, display: false));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final segments = tokenize(content);
    if (segments.isEmpty) {
      return Text('', style: style);
    }
    final baseStyle =
        style ?? DefaultTextStyle.of(context).style;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final seg in segments)
          if (seg.isMath)
            Math.tex(
              seg.text,
              mathStyle: seg.display ? MathStyle.display : MathStyle.text,
              textStyle: baseStyle,
              onErrorFallback: (err) => Text(
                stripSimpleHtml(seg.text),
                style: baseStyle,
              ),
            )
          else
            Text(seg.text, style: baseStyle),
      ],
    );
  }
}
