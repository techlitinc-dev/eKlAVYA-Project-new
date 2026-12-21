import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';
import '../tokens/typography.dart';

/// Strips simple HTML tags and unescapes common HTML entities for clean text/LaTeX
/// rendering.
String stripSimpleHtml(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class LatexSegment {
  const LatexSegment(this.text, {required this.isMath, required this.display});

  final String text;
  final bool isMath;
  final bool display;
}

/// Tokenized LaTeX + plain-text renderer.
///
/// Splits [content] on `$$...$$` (display) then `$...$` (inline) delimiters,
/// unescapes HTML entities, and renders alternating [Text] (defaulting to
/// [EklavyaTypography.body]) and [Math.tex] widgets. Display-mode math is
/// centered with 8 px vertical padding.
class LatexRenderer extends StatelessWidget {
  const LatexRenderer({super.key, required this.content, this.style});

  final String content;
  final TextStyle? style;

  static List<LatexSegment> tokenize(String content) {
    final segments = <LatexSegment>[];
    if (content.isEmpty) return segments;

    // Display math first: $$...$$
    final displayRe = RegExp(r'\$\$([\s\S]*?)\$\$');
    var rest = content;
    var match = displayRe.firstMatch(rest);
    while (match != null) {
      final before = rest.substring(0, match.start);
      segments.addAll(_inlineSegments(before));
      segments.add(
        LatexSegment(
          _unescapeEntities(match.group(1)!).trim(),
          isMath: true,
          display: true,
        ),
      );
      rest = rest.substring(match.end);
      match = displayRe.firstMatch(rest);
    }
    segments.addAll(_inlineSegments(rest));
    return segments;
  }

  static String _unescapeEntities(String raw) => raw
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");

  static List<LatexSegment> _inlineSegments(String text) {
    final out = <LatexSegment>[];
    final inlineRe = RegExp(r'\$([^$\n]+?)\$');
    var rest = text;
    var match = inlineRe.firstMatch(rest);
    while (match != null) {
      if (match.start > 0) {
        final plain = stripSimpleHtml(rest.substring(0, match.start));
        if (plain.isNotEmpty) {
          out.add(LatexSegment(plain, isMath: false, display: false));
        }
      }
      out.add(
        LatexSegment(
          _unescapeEntities(match.group(1)!).trim(),
          isMath: true,
          display: false,
        ),
      );
      rest = rest.substring(match.end);
      match = inlineRe.firstMatch(rest);
    }
    if (rest.isNotEmpty) {
      final plain = stripSimpleHtml(rest);
      if (plain.isNotEmpty) {
        out.add(LatexSegment(plain, isMath: false, display: false));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? EklavyaTypography.body;
    final segments = tokenize(content);
    if (segments.isEmpty) {
      return Text('', style: baseStyle);
    }

    // Group inline runs inside Wrap; render display math centered with 8 px vertical padding.
    final children = <Widget>[];
    final inlineRun = <Widget>[];

    void flushInlineRun() {
      if (inlineRun.isEmpty) return;
      children.add(
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4.0,
          children: List<Widget>.from(inlineRun),
        ),
      );
      inlineRun.clear();
    }

    for (final seg in segments) {
      if (seg.isMath && seg.display) {
        flushInlineRun();
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Center(
              child: Math.tex(
                seg.text,
                mathStyle: MathStyle.display,
                textStyle: baseStyle,
                onErrorFallback: (_) => Text(
                  stripSimpleHtml(seg.text),
                  style: baseStyle,
                ),
              ),
            ),
          ),
        );
      } else if (seg.isMath) {
        inlineRun.add(
          Math.tex(
            seg.text,
            mathStyle: MathStyle.text,
            textStyle: baseStyle,
            onErrorFallback: (_) => Text(
              stripSimpleHtml(seg.text),
              style: baseStyle,
            ),
          ),
        );
      } else {
        inlineRun.add(Text(seg.text, style: baseStyle));
      }
    }
    flushInlineRun();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
