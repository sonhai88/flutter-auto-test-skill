# Rule V06 — Content Preview Quality

## Patterns

### 6.1 URL raw text trong message list
**BAD**: `https://stg.lgram.jp/instagram/form-answer/form-re...`
**GOOD options**:
- Domain + title: `🔗 lgram.jp · Form Answer`
- OG preview card với image + title + description
- Smart shortcut: `🔗 Form Answer (lgram.jp)`

### 6.2 Image URL không load preview
**BAD**: text "https://cdn.app.com/img/12345.jpg"
**GOOD**: thumbnail inline

### 6.3 File link không type icon
**BAD**: text "document.pdf"
**GOOD**: `📄 document.pdf · 2.4 MB`

### 6.4 Long text truncate giữa từ
**BAD**: `form-re...` cắt giữa "result"
**FIX**: 
- `maxLines: 2 + ellipsis: TextOverflow.ellipsis` ở chỗ word boundary
- Hoặc dùng `package:text_overflow_ellipsis` smart truncate

### 6.5 Mention/hashtag không styled
**BAD**: `@user mentioned you` text plain
**GOOD**: `@user` highlight color (link blue) hoặc background pill

### 6.6 Emoji rendering inconsistent
**BAD**: emoji size lệch với text (too small/big)
**FIX**: ensure `EmojiData.size = text.style.fontSize × 1.2`

## Severity

| Pattern | Severity |
|---|---|
| Raw URL trong content-heavy app | WARN |
| Truncate mid-word | INFO |
| File link no icon | INFO |
| Image URL no preview (chat app) | WARN |
| Mention no styling | INFO |

## Concrete (itg-mobile)

Row havi2162: `https://stg.lgram.jp/instagram/form-answer/form-re...`
- ❌ Raw URL exposed
- ❌ Truncate mid-word
- ❌ KHÔNG có favicon/domain indicator
- ❌ KHÔNG có tap-to-preview gesture indicator

→ Severity WARN, fix:
```dart
class LinkPreviewWidget extends StatelessWidget {
  final String url;
  
  @override
  Widget build(BuildContext context) {
    final uri = Uri.parse(url);
    return Row(children: [
      Icon(LmeIcons.link, size: 14, color: AppColors.link),
      SizedBox(width: 4),
      Text(uri.host, style: TextStyle(color: AppColors.link, fontWeight: w500)),
      Text(' · ', style: TextStyle(color: AppColors.textMuted)),
      Expanded(child: Text(
        guessTitle(uri),  // e.g., "Form Answer"
        overflow: TextOverflow.ellipsis,
      )),
    ]);
  }
}
```
