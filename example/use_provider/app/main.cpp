#include <codec.hpp>

int main() {
  return codec_version() == CODEC_VERSION_MAJOR ? 0 : 1;
}
