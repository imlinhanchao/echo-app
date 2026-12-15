import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 手柄触控热区边长（符合 48dp 无障碍触控标准）。
const double kSelectionHandleTouchSize = 48.0;

/// 手柄视觉水滴尺寸。
const double kSelectionHandleVisualSize = 18.0;

/// 手柄视觉水滴顶部与选中行底边之间的间距。
const double kSelectionHandleTopGap = 2.0;

/// 拖拽选词时悬浮放大镜尺寸。
const Size kSelectionMagnifierSize = Size(124.0, 52.0);

/// 长按后触发自由划选的移动死区（小于该距离保留初始智能选词）。
const double kLongPressMoveDeadZone = 10.0;

/// 单个选区手柄在 Overlay 坐标系下的布局参数。
class SelectionHandleLayout {
  const SelectionHandleLayout({
    required this.touchLeft,
    required this.touchTop,
    required this.touchSize,
    required this.visualLeftInTouch,
    required this.visualTopInTouch,
    required this.visualSize,
  });

  final double touchLeft;
  final double touchTop;
  final double touchSize;
  final double visualLeftInTouch;
  final double visualTopInTouch;
  final double visualSize;
}

/// 过滤换行符等零宽/零高退化选区盒，避免手柄跳到空行边界；若全退化则安全回退原列表。
List<TextBox> normalizeSelectionBoxes(List<TextBox> boxes) {
  if (boxes.isEmpty) return boxes;
  final filtered = <TextBox>[
    for (final box in boxes)
      if (box.right - box.left > 0.5 && box.bottom - box.top > 0.5) box,
  ];
  return filtered.isNotEmpty ? filtered : boxes;
}

/// 在 Overlay 坐标系下计算外置选区手柄的触控框与视觉水滴位置。
///
/// 起始手柄向左外伸、结束手柄向右外伸，确保单字选区时两个 48×48 触控区不重叠，
/// 同时视觉水滴的尖角严格对齐选中文字边缘并保持在屏幕安全边界内。
SelectionHandleLayout computeSelectionHandleLayout({
  required Offset anchor,
  required bool isStart,
  required Size overlaySize,
}) {
  final maxVisualLeft = math.max(
    2.0,
    overlaySize.width - kSelectionHandleVisualSize - 2.0,
  );
  final maxVisualTop = math.max(
    2.0,
    overlaySize.height - kSelectionHandleVisualSize - 2.0,
  );
  final rawVisualLeft =
      isStart ? anchor.dx - kSelectionHandleVisualSize : anchor.dx;
  final rawVisualTop = anchor.dy + kSelectionHandleTopGap;
  final visualLeft = rawVisualLeft.clamp(2.0, maxVisualLeft).toDouble();
  final visualTop = rawVisualTop.clamp(2.0, maxVisualTop).toDouble();

  final maxTouchLeft = math.max(
    0.0,
    overlaySize.width - kSelectionHandleTouchSize,
  );
  final maxTouchTop = math.max(
    0.0,
    overlaySize.height - kSelectionHandleTouchSize,
  );
  final rawTouchLeft = isStart
      ? anchor.dx - (kSelectionHandleTouchSize - 4.0)
      : anchor.dx - 4.0;
  final rawTouchTop = anchor.dy - 4.0;
  final touchLeft = rawTouchLeft.clamp(0.0, maxTouchLeft).toDouble();
  final touchTop = rawTouchTop.clamp(0.0, maxTouchTop).toDouble();

  return SelectionHandleLayout(
    touchLeft: touchLeft,
    touchTop: touchTop,
    touchSize: kSelectionHandleTouchSize,
    visualLeftInTouch: visualLeft - touchLeft,
    visualTopInTouch: visualTop - touchTop,
    visualSize: kSelectionHandleVisualSize,
  );
}

({int start, int end}) _trimEdgeNewlines(
  int start,
  int end,
  int textLength,
  String? text,
) {
  if (text == null || text.length != textLength) {
    return (start: start, end: end);
  }
  var s = start;
  var e = end;
  while (s < e - 1 && text[s] == '\n') {
    s++;
  }
  while (e > s + 1 && text[e - 1] == '\n') {
    e--;
  }
  return (start: s, end: e);
}

/// 根据固定锚点 [anchor] 与当前拖拽光标偏移 [currentOffset] 计算最新选区范围。
///
/// 当拖拽端越过固定锚点时，自动翻转选区方向并报告当前移动侧（[movingIsStart]），
/// 避免静态 `isStart` 在交叉后发生选区坍缩或反转跳变。
({int start, int end, bool movingIsStart, bool preferForwardOnEqual})?
computeDraggedSelectionRange({
  required int anchor,
  required int currentOffset,
  required int textLength,
  required bool preferForwardOnEqual,
  String? text,
}) {
  if (textLength <= 0) return null;
  final safeAnchor = anchor.clamp(0, textLength);
  final safeOffset = currentOffset.clamp(0, textLength);

  int start;
  int end;
  bool movingIsStart;
  bool nextPreferForward;

  if (safeOffset < safeAnchor) {
    start = safeOffset;
    end = safeAnchor;
    movingIsStart = true;
    nextPreferForward = false;
  } else if (safeOffset > safeAnchor) {
    start = safeAnchor;
    end = safeOffset;
    movingIsStart = false;
    nextPreferForward = true;
  } else {
    nextPreferForward = preferForwardOnEqual;
    if (preferForwardOnEqual && safeAnchor < textLength) {
      start = safeAnchor;
      end = safeAnchor + 1;
      movingIsStart = false;
    } else if (safeAnchor > 0) {
      start = safeAnchor - 1;
      end = safeAnchor;
      movingIsStart = true;
    } else {
      start = 0;
      end = math.min(1, textLength);
      movingIsStart = false;
    }
  }

  final trimmed = _trimEdgeNewlines(start, end, textLength, text);
  return (
    start: trimmed.start,
    end: trimmed.end,
    movingIsStart: movingIsStart,
    preferForwardOnEqual: nextPreferForward,
  );
}

/// 计算长按不松手滑选时的字符范围，始终以最初按下的字符 [hitOffset] 为固定起点并包含该字。
({int start, int end, bool movingIsStart})? computeLongPressSweepRange({
  required int hitOffset,
  required int currentOffset,
  required int textLength,
  String? text,
}) {
  if (textLength <= 0) return null;
  final hit = hitOffset.clamp(0, textLength - 1);
  final raw = currentOffset.clamp(0, textLength);

  final int start;
  final int end;
  final bool movingIsStart;
  if (raw >= hit) {
    start = hit;
    end = math.max(hit + 1, raw).clamp(hit + 1, textLength);
    movingIsStart = false;
  } else {
    start = raw;
    end = math.min(textLength, hit + 1);
    movingIsStart = true;
  }

  final trimmed = _trimEdgeNewlines(start, end, textLength, text);
  return (
    start: trimmed.start,
    end: trimmed.end,
    movingIsStart: movingIsStart,
  );
}

/// 计算拖拽放大镜（Loupe）在 Overlay 坐标系下的无遮挡矩形区域。
Rect computeMagnifierRect({
  required Size overlaySize,
  required Offset focalPoint,
  required Offset fingerPoint,
  required double safeTop,
  required double safeBottom,
  Size magnifierSize = kSelectionMagnifierSize,
}) {
  final maxLeft = math.max(12.0, overlaySize.width - 12.0 - magnifierSize.width);
  final left = (focalPoint.dx - magnifierSize.width / 2)
      .clamp(12.0, maxLeft)
      .toDouble();

  final minTop = safeTop + 4.0;
  final maxTop = math.max(
    minTop,
    overlaySize.height - safeBottom - magnifierSize.height - 4.0,
  );

  final aboveTop =
      math.min(focalPoint.dy, fingerPoint.dy) - magnifierSize.height - 34.0;
  final double top;
  if (aboveTop >= minTop) {
    top = aboveTop;
  } else {
    final nearFocalAbove = focalPoint.dy - magnifierSize.height - 16.0;
    if (nearFocalAbove >= minTop) {
      top = nearFocalAbove;
    } else {
      final belowTop = math.max(focalPoint.dy, fingerPoint.dy) + 36.0;
      top = belowTop.clamp(minTop, maxTop).toDouble();
    }
  }

  return Rect.fromLTWH(
    left,
    top,
    magnifierSize.width,
    magnifierSize.height,
  );
}
