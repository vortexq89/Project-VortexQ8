# The built-in library

The app looks for `library.vxq` in this folder. It holds the text of all
knowledge packs in one file that can be searched quickly. The file is built from
the packs, and too large to be a part of this repository:

    git clone --depth 1 --branch knowledge-packs \
      https://github.com/vortexq89/Project-VortexQ8 ../knowledge-packs
    dart run tool/build_knowledge.dart ../knowledge-packs

Without the file the app works as well, only without its library. The packs have
a `licenses` folder that says who wrote them and how they may be shared.
