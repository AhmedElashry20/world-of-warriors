# The engine-neutral game rules and their tests, without Unreal (any C++17 compiler).
#   cmake -S unreal/RulesTests -B build/rules && cmake --build build/rules && build/rules/wow_rules_tests
cmake_minimum_required(VERSION 3.16)
project(WowRulesTests CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
file(GLOB RULES ../Source/WorldOfWarriors/Rules/*.cpp)
file(GLOB TESTS *.cpp)
add_executable(wow_rules_tests ${TESTS} ${RULES})
if(MSVC)
  target_compile_options(wow_rules_tests PRIVATE /W4 /WX)
else()
  target_compile_options(wow_rules_tests PRIVATE -Wall -Wextra -Wshadow -Wconversion -Werror)
endif()
