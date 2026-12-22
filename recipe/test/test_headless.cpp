// Headless runtime test, based on the reproducer of
// https://github.com/conda-forge/panda3d-feedstock/issues/90
//
// On macOS, the versioned and unversioned dylibs used to be installed as
// separate copies. Both were loaded at runtime, each one registering its own
// types, and the program aborted.
//
// The software renderer (p3tinydisplay) is used with an offscreen buffer, so
// neither a display nor a GPU is needed.
#include <panda3d/pandaFramework.h>
#include <panda3d/pandaSystem.h>
#include <panda3d/load_prc_file.h>

#include <iostream>

int main(int argc, char *argv[]) {
  // Must be done before opening the framework
  load_prc_file_data("test_headless",
                     "load-display p3tinydisplay\n"
                     "window-type offscreen\n"
                     "audio-library-name null\n"
                     "model-cache-dir\n");

  PandaFramework framework;
  framework.open_framework(argc, argv);

  WindowFramework *window = framework.open_window();
  if (window == nullptr) {
    std::cerr << "ERROR: could not open the offscreen buffer" << std::endl;
    return 1;
  }

  NodePath model = window->load_model(framework.get_models(), "smiley");
  if (model.is_empty() || model.find("**/+GeomNode").is_empty()) {
    std::cerr << "ERROR: could not load the smiley model" << std::endl;
    return 1;
  }
  model.reparent_to(window->get_render());
  model.set_pos(0, 10, 0);

  // Render a few frames instead of entering the (infinite) main loop
  Thread *current_thread = Thread::get_current_thread();
  for (int i = 0; i < 3; ++i) {
    if (!framework.do_frame(current_thread)) {
      std::cerr << "ERROR: framework stopped at frame " << i << std::endl;
      return 1;
    }
  }

  framework.close_framework();
  std::cout << "Headless test OK" << std::endl;
  return 0;
}
