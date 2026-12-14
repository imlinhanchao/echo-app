import 'dart:io';

import 'package:crypto/crypto.dart';

/// 书籍源文件字节哈希（跨设备与重新导入稳定标识）。
///
/// 按原始电子书文件字节流计算 64 位小写十六进制 SHA-256；
/// 同一份文件在不同设备或删书重导后始终得到同一哈希，用于关联阅读划线与笔记。
abstract final class BookFileHash {
  static final RegExp _hexDigestPattern = RegExp(r'^[0-9a-f]{64}$');

  /// 是否是合法的 64 位小写十六进制 SHA-256 摘要。
  static bool isValid(String value) => _hexDigestPattern.hasMatch(value);

  /// 对内存中的书籍源字节计算 SHA-256；空字节返回空串。
  static String ofBytes(List<int> bytes) {
    if (bytes.isEmpty) return '';
    return sha256.convert(bytes).toString();
  }

  /// 流式读取本地书籍源文件计算 SHA-256；文件不存在或为空时返回空串。
  static Future<String> ofFile(File file) async {
    if (!await file.exists()) return '';
    if (await file.length() <= 0) return '';
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
