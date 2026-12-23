import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';
import '../tokens/typography.dart';

String _unescapeHtmlEntities(String raw) => raw
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll('&ndash;', '–')
    .replaceAll('&mdash;', '—')
    .replaceAll('&times;', '×')
    .replaceAll('&divide;', '÷')
    .replaceAll('&plusmn;', '±')
    .replaceAll('&deg;', '°')
    .replaceAll('&rarr;', '→')
    .replaceAll('&larr;', '←')
    .replaceAll('&le;', '≤')
    .replaceAll('&ge;', '≥')
    .replaceAll('&ne;', '≠')
    .replaceAll('&approx;', '≈')
    .replaceAll('&infin;', '∞')
    .replaceAll('&alpha;', 'α')
    .replaceAll('&beta;', 'β')
    .replaceAll('&gamma;', 'γ')
    .replaceAll('&delta;', 'δ')
    .replaceAll('&theta;', 'θ')
    .replaceAll('&lambda;', 'λ')
    .replaceAll('&mu;', 'μ')
    .replaceAll('&pi;', 'π')
    .replaceAll('&sigma;', 'σ')
    .replaceAll('&omega;', 'ω');

/// Strips simple HTML tags and unescapes common HTML entities into a single-line
/// plain-text string (e.g. for search queries or compact previews).
String stripSimpleHtml(String html) => _unescapeHtmlEntities(html)
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Normalizes HTML block/line tags while preserving paragraph breaks and bullet
/// structure for multi-line rich rendering.
String normalizeRichText(String html) {
  var text = html
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|h[1-6]|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp(r'</li>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  text = _unescapeHtmlEntities(text);
  // Collapse horizontal spaces per line while preserving intentional newlines.
  text = text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return text;
}

class LatexSegment {
  const LatexSegment(this.text, {required this.isMath, required this.display});

  final String text;
  final bool isMath;
  final bool display;
}

/// Tokenized LaTeX + formatted rich-text renderer.
///
/// Splits [content] on `$$...$$` (display) then `$...$` (inline) delimiters,
/// unescapes HTML entities, preserves paragraph breaks, renders simple Markdown
/// (`**bold**`, `*italic*`, `` `code` ``, `### Heading`, `- bullet`), and flows
/// inline [Math.tex] spans seamlessly within [Text.rich]. Display-mode math is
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
          _unescapeHtmlEntities(match.group(1)!).trim(),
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

  static List<LatexSegment> _inlineSegments(String text) {
    final out = <LatexSegment>[];
    final inlineRe = RegExp(r'\$([^$\n]+?)\$');
    var rest = text;
    var match = inlineRe.firstMatch(rest);
    while (match != null) {
      if (match.start > 0) {
        final plain = normalizeRichText(rest.substring(0, match.start));
        if (plain.isNotEmpty) {
          out.add(LatexSegment(plain, isMath: false, display: false));
        }
      }
      out.add(
        LatexSegment(
          _unescapeHtmlEntities(match.group(1)!).trim(),
          isMath: true,
          display: false,
        ),
      );
      rest = rest.substring(match.end);
      match = inlineRe.firstMatch(rest);
    }
    if (rest.isNotEmpty) {
      final plain = normalizeRichText(rest);
      if (plain.isNotEmpty) {
        out.add(LatexSegment(plain, isMath: false, display: false));
      }
    }
    return out;
  }

  static List<InlineSpan> _parseInlineMarkdown(
    String text,
    TextStyle baseStyle,
  ) {
    // Format markdown headings/bullets at line starts cleanly.
    final lines = text.split('\n');
    final spans = <InlineSpan>[];
    final tokenRe = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`');

    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      var lineStyle = baseStyle;

      final headingMatch = RegExp(r'^#{1,6}\s+(.+)$').firstMatch(line);
      if (headingMatch != null) {
        line = headingMatch.group(1)!;
        lineStyle = baseStyle.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: (baseStyle.fontSize ?? 16.0) + 1.5,
        );
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        line = '• ${line.substring(2)}';
      }

      var lastEnd = 0;
      for (final m in tokenRe.allMatches(line)) {
        if (m.start > lastEnd) {
          spans.add(
            TextSpan(text: line.substring(lastEnd, m.start), style: lineStyle),
          );
        }
        if (m.group(1) != null) {
          spans.add(
            TextSpan(
              text: m.group(1),
              style: lineStyle.copyWith(fontWeight: FontWeight.w700),
            ),
          );
        } else if (m.group(2) != null) {
          spans.add(
            TextSpan(
              text: m.group(2),
              style: lineStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          );
        } else if (m.group(3) != null) {
          spans.add(
            TextSpan(
              text: m.group(3),
              style: lineStyle.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        lastEnd = m.end;
      }
      if (lastEnd < line.length) {
        spans.add(TextSpan(text: line.substring(lastEnd), style: lineStyle));
      }
      if (i < lines.length - 1) {
        spans.add(TextSpan(text: '\n', style: baseStyle));
      }
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? EklavyaTypography.body;
    final segments = tokenize(content);
    if (segments.isEmpty) {
      return Text('', style: baseStyle);
    }

    final children = <Widget>[];
    final inlineSpans = <InlineSpan>[];

    void flushInlineRun() {
      if (inlineSpans.isEmpty) return;
      children.add(
        Text.rich(
          TextSpan(
            style: baseStyle,
            children: List<InlineSpan>.from(inlineSpans),
          ),
        ),
      );
      inlineSpans.clear();
    }

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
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
        if (inlineSpans.isNotEmpty) {
          inlineSpans.add(TextSpan(text: ' ', style: baseStyle));
        }
        inlineSpans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Math.tex(
              seg.text,
              mathStyle: MathStyle.text,
              textStyle: baseStyle,
              onErrorFallback: (_) => Text(
                stripSimpleHtml(seg.text),
                style: baseStyle,
              ),
            ),
          ),
        );
        if (i + 1 < segments.length &&
            !segments[i + 1].isMath &&
            !segments[i + 1].text.startsWith(RegExp(r'^[,.;:!?\)]'))) {
          inlineSpans.add(TextSpan(text: ' ', style: baseStyle));
        }
      } else {
        inlineSpans.addAll(_parseInlineMarkdown(seg.text, baseStyle));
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
