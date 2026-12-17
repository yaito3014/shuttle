#include <catch_noncopyable.hpp>
#include <type_traits>

struct Job : Catch::Detail::NonCopyable {};
static_assert(!std::is_copy_constructible<Job>::value, "copyable");
int evaluate(int value);
int main() { return evaluate(4) == 24 ? 0 : 1; }
