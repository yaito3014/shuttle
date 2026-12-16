#include <codec.hpp>

int viewer_version();

int main() {
  return viewer_version() == codec_version() && codec_version() == CODEC_VERSION_MAJOR ? 0 : 1;
}
