import 'dart:math';

/// Text and cards are not wider than this on a large screen.
const maxContentWidth = 720.0;

/// What to leave free on both sides, so that the middle is not too wide but all of it scrolls.
double sideSpace(double width) => max(0, (width - maxContentWidth) / 2);
