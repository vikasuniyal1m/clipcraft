// Shared mode enum for the Photo editor's "Creative" bakes: sky
// replacement and style-transfer-look filters. One shared slot since
// they're mutually exclusive with each other and with Cutout/Face/
// Object/Pose anyway (see PhotoProject.renderImagePath).

enum PhotoCreativeMode {
  none,
  skyBlue,
  skySunset,
  skyDramatic,
  styleCartoon,
  styleSketch,
  styleOilPainting,
}
