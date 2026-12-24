/// Sizes are counted in steps of 1000, as Hugging Face and GitHub do.
const bytesPerGb = 1000 * 1000 * 1000;

/// A size to show, such as "21.2 MB".
String formatSize(num bytes) {
  if (bytes < 1e6) return '${(bytes / 1e3).ceil()} KB';
  if (bytes < 1e9) return '${(bytes / 1e6).toStringAsFixed(1)} MB';
  return '${(bytes / bytesPerGb).toStringAsFixed(2)} GB';
}
