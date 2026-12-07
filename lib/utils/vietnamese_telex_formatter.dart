import 'package:flutter/services.dart';

/// Bộ chuyển đổi gõ Tiếng Việt Telex tự động (Vietnamese Telex Input Engine)
/// Hoạt động trực tiếp trên Flutter, giúp gõ có dấu mượt mà ngay cả trên
/// máy ảo Android Studio (Pixel 8) mà không bị lỗi nuốt ký tự hay mất dấu.
class VietnameseTelexEngine {
  static final Map<String, int> _toneKeys = {
    's': 1, // Sắc
    'f': 2, // Huyền
    'r': 3, // Hỏi
    'x': 4, // Ngã
    'j': 5, // Nặng
  };

  static final Map<String, List<String>> _vowelToneMap = {
    'a': ['a', 'á', 'à', 'ả', 'ã', 'ạ'],
    'A': ['A', 'Á', 'À', 'Ả', 'Ã', 'Ạ'],
    'ă': ['ă', 'ắ', 'ằ', 'ẳ', 'ẵ', 'ặ'],
    'Ă': ['Ă', 'Ắ', 'Ằ', 'Ẳ', 'Ẵ', 'Ặ'],
    'â': ['â', 'ấ', 'ầ', 'ẩ', 'ẫ', 'ậ'],
    'Â': ['Â', 'Ấ', 'Ầ', 'Ẩ', 'Ẫ', 'Ậ'],
    'e': ['e', 'é', 'è', 'ẻ', 'ẽ', 'ẹ'],
    'E': ['E', 'É', 'È', 'Ẻ', 'Ẽ', 'Ẹ'],
    'ê': ['ê', 'ế', 'ề', 'ể', 'ễ', 'ệ'],
    'Ê': ['Ê', 'Ế', 'Ề', 'Ể', 'Ễ', 'Ệ'],
    'i': ['i', 'í', 'ì', 'ỉ', 'ĩ', 'ị'],
    'I': ['I', 'Í', 'Ì', 'Ỉ', 'Ĩ', 'Ị'],
    'o': ['o', 'ó', 'ò', 'ỏ', 'õ', 'ọ'],
    'O': ['O', 'Ó', 'Ò', 'Ỏ', 'Õ', 'Ọ'],
    'ô': ['ô', 'ố', 'ồ', 'ổ', 'ỗ', 'ộ'],
    'Ô': ['Ô', 'Ố', 'Ồ', 'Ổ', 'Ỗ', 'Ộ'],
    'ơ': ['ơ', 'ớ', 'ờ', 'ở', 'ỡ', 'ợ'],
    'Ơ': ['Ơ', 'Ớ', 'Ờ', 'Ở', 'Ỡ', 'Ợ'],
    'u': ['u', 'ú', 'ù', 'ủ', 'ũ', 'ụ'],
    'U': ['U', 'Ú', 'Ù', 'Ủ', 'Ũ', 'Ụ'],
    'ư': ['ư', 'ứ', 'ừ', 'ử', 'ữ', 'ự'],
    'Ư': ['Ư', 'Ứ', 'Ừ', 'Ử', 'Ữ', 'Ự'],
    'y': ['y', 'ý', 'ỳ', 'ỷ', 'ỹ', 'ỵ'],
    'Y': ['Y', 'Ý', 'Ỳ', 'Ỷ', 'Ỹ', 'Ỵ'],
  };

  /// Chuyển đổi một từ đơn từ ký tự Telex sang Tiếng Việt có dấu
  static String convertWord(String raw) {
    if (raw.isEmpty) return raw;

    String text = raw;

    // 1. Phụ âm 'đ' / 'Đ'
    text = text
        .replaceAll('dd', 'đ')
        .replaceAll('Dd', 'Đ')
        .replaceAll('DD', 'Đ')
        .replaceAll('dD', 'đ');

    // 2. Nguyên âm đôi & móc (â, ă, ê, ô, ơ, ư, ươ)
    text = text
        .replaceAll('uow', 'ươ')
        .replaceAll('Uow', 'Ươ')
        .replaceAll('UOW', 'ƯƠ');
    text = text.replaceAll('aa', 'â').replaceAll('Aa', 'Â').replaceAll('AA', 'Â');
    text = text.replaceAll('aw', 'ă').replaceAll('Aw', 'Ă').replaceAll('AW', 'Ă');
    text = text.replaceAll('ee', 'ê').replaceAll('Ee', 'Ê').replaceAll('EE', 'Ê');
    text = text.replaceAll('oo', 'ô').replaceAll('Oo', 'Ô').replaceAll('OO', 'Ô');
    text = text.replaceAll('ow', 'ơ').replaceAll('Ow', 'Ơ').replaceAll('OW', 'Ơ');
    text = text.replaceAll('uw', 'ư').replaceAll('Uw', 'Ư').replaceAll('UW', 'Ư');

    // Ký tự 'w' đơn lẻ đứng đầu từ
    if (text.startsWith('w')) {
      text = 'ư${text.substring(1)}';
    } else if (text.startsWith('W')) {
      text = 'Ư${text.substring(1)}';
    }

    // 3. Phím thanh điệu Telex: s (sắc), f (huyền), r (hỏi), x (ngã), j (nặng)
    int tone = 0;
    int toneIndex = -1;

    for (int i = text.length - 1; i >= 0; i--) {
      final char = text[i].toLowerCase();
      if (_toneKeys.containsKey(char)) {
        final before = text.substring(0, i);
        // Kiểm tra phía trước có nguyên âm hợp lệ
        if (RegExp(r'[aăâeêioôơuưyAĂÂEÊIOÔƠUƯY]').hasMatch(before)) {
          tone = _toneKeys[char]!;
          toneIndex = i;
          break;
        }
      }
    }

    if (tone > 0 && toneIndex != -1) {
      final wordWithoutTone =
          text.substring(0, toneIndex) + text.substring(toneIndex + 1);

      // Quy tắc đặt dấu thanh:
      // Ưu tiên 1: các nguyên âm có mũ / móc (ê, ơ, ư, â, ă, ô)
      int targetVowelIndex = -1;
      for (int i = 0; i < wordWithoutTone.length; i++) {
        final c = wordWithoutTone[i];
        if ('êêơơưưââăăôôÊÊƠƠƯƯÂÂĂĂÔÔ'.contains(c)) {
          targetVowelIndex = i;
          break;
        }
      }

      // Ưu tiên 2: Tìm nguyên âm thích hợp theo ngữ âm Tiếng Việt
      if (targetVowelIndex == -1) {
        final vowelIndices = <int>[];
        for (int i = 0; i < wordWithoutTone.length; i++) {
          if (_vowelToneMap.containsKey(wordWithoutTone[i])) {
            vowelIndices.add(i);
          }
        }

        if (vowelIndices.length == 1) {
          targetVowelIndex = vowelIndices[0];
        } else if (vowelIndices.length == 2) {
          final lastChar = wordWithoutTone[wordWithoutTone.length - 1];
          final endsWithConsonant = !_vowelToneMap.containsKey(lastChar);
          if (endsWithConsonant) {
            targetVowelIndex = vowelIndices[1];
          } else {
            final pair = wordWithoutTone
                .substring(vowelIndices[0], vowelIndices[1] + 1)
                .toLowerCase();
            if (pair == 'oa' || pair == 'oe' || pair == 'uy') {
              targetVowelIndex = vowelIndices[1];
            } else {
              targetVowelIndex = vowelIndices[0];
            }
          }
        } else if (vowelIndices.length > 2) {
          targetVowelIndex = vowelIndices[1];
        }
      }

      // Đặt dấu thanh vào nguyên âm xác định
      if (targetVowelIndex != -1) {
        final v = wordWithoutTone[targetVowelIndex];
        if (_vowelToneMap.containsKey(v)) {
          final replacement = _vowelToneMap[v]![tone];
          text = wordWithoutTone.substring(0, targetVowelIndex) +
              replacement +
              wordWithoutTone.substring(targetVowelIndex + 1);
        }
      }
    }

    return text;
  }

  /// Chuyển đổi toàn bộ chuỗi văn bản theo từng từ
  static String convertFullText(String input) {
    if (input.isEmpty) return input;

    final buffer = StringBuffer();
    final wordBuffer = StringBuffer();

    for (int i = 0; i < input.length; i++) {
      final char = input[i];
      if (char == ' ' ||
          char == '\n' ||
          char == '\t' ||
          char == ',' ||
          char == '.' ||
          char == '-' ||
          char == '/') {
        if (wordBuffer.isNotEmpty) {
          buffer.write(convertWord(wordBuffer.toString()));
          wordBuffer.clear();
        }
        buffer.write(char);
      } else {
        wordBuffer.write(char);
      }
    }

    if (wordBuffer.isNotEmpty) {
      buffer.write(convertWord(wordBuffer.toString()));
    }

    return buffer.toString();
  }
}

/// TextInputFormatter áp dụng bộ gõ Telex trực tiếp vào TextField
class VietnameseTelexFormatter extends TextInputFormatter {
  const VietnameseTelexFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Nếu người dùng nhấn xoá (Backspace), cho phép xoá tự nhiên
    if (newValue.text.length < oldValue.text.length) {
      return newValue;
    }

    // Chuyển đổi chuỗi theo Telex
    final converted = VietnameseTelexEngine.convertFullText(newValue.text);
    if (converted == newValue.text) {
      return newValue;
    }

    // Điều chỉnh lại vị trí con trỏ (cursor) tương ứng với độ lệch ký tự
    final diff = converted.length - newValue.text.length;
    final newOffset =
        (newValue.selection.end + diff).clamp(0, converted.length);

    return TextEditingValue(
      text: converted,
      selection: TextSelection.collapsed(offset: newOffset),
    );
  }
}

