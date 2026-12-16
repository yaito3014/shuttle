#include <stdio.h>

int main(int argc, char **argv) {
  if (argc != 2) return 1;
  FILE *out = fopen(argv[1], "w");
  if (!out) return 1;
  fputs("#define GENERATED_VALUE 17\n", out);
  return fclose(out);
}
