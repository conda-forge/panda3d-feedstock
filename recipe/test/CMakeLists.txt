cmake_minimum_required(VERSION 3.15)

# The entire purpose of this project is to test a correct installation of
# panda3d, by linking a simple executable against it.
project(Panda3dTestConda)

set(CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}")

find_package(Panda3d REQUIRED)
find_package(Eigen3 REQUIRED CONFIG)
# Panda3D headers have inline functions using pthread directly, which is not part
# of libc before glibc 2.34
set(THREADS_PREFER_PTHREAD_FLAG ON)
find_package(Threads REQUIRED)

add_executable(TestExe test.cpp)
target_link_libraries(TestExe PUBLIC 
  Eigen3::Eigen
  panda3d::panda
  panda3d::pandaexpress
  panda3d::p3dtoolconfig
  panda3d::p3dtool
  panda3d::p3framework)

# Same as above, but meant to be executed (no display required)
add_executable(TestHeadless test_headless.cpp)
target_link_libraries(TestHeadless PUBLIC
  Eigen3::Eigen
  panda3d::p3framework
  panda3d::panda
  panda3d::pandaexpress
  panda3d::p3dtoolconfig
  panda3d::p3dtool
  Threads::Threads)
get_filename_component(Panda3d_LIBRARY_DIR "${Panda3d_panda_LIBRARY}" DIRECTORY)
set_target_properties(TestHeadless PROPERTIES BUILD_RPATH "${Panda3d_LIBRARY_DIR}")
