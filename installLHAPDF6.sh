#!/bin/bash

set_environment () {

  echo " Set environment variables"

  # Here, define your installation paths, versions etc.
  gccversion="$(gcc -dumpversion)"
  BOOST="$1"
  INSTALLD="$2"
  VERSION="$3"
  TARBALL="$4"
  PYVAR="$5"
  CXXFLAGS="$6"
  LOCAL=$INSTALLD

   mkdir $LOCAL/python$PYVAR 2&>/dev/null
   mkdir $LOCAL/python$PYVAR/bin
   export PYTHONPATH=$PYTHONPATH:$LOCAL/python$PYVAR
   ln -s `which python$PYVAR` $LOCAL/python$PYVAR/bin/python
   export PATH=$LOCAL/python$PYVAR/bin/:$PATH

  # set SLC5 platform name:
  LCG_PLATFORM=i686
  if [[ "$(uname -m)" == "x86_64" ]] ; then
    LCG_PLATFORM=x86_64
  fi

  unameOut="$(uname -s)"
case "${unameOut}" in
    Linux*)     machine=Linux;;
    Darwin*)    machine=Mac;;
    CYGWIN*)    machine=Cygwin;;
    MINGW*)     machine=MinGw;;
    MSYS_NT*)   machine=Git;;
    *)          machine="UNKNOWN:${unameOut}"
esac

}

run () {

  workd=$(pwd)

  echo " Unpack LHAPDF"
  tar xvzf $TARBALL

  echo "running on ${machine}"

  echo " Enter LHAPDF6 directory"
  cd LHAPDF-${VERSION}/

  if [[ $machine == "Mac" ]] ; then
      sed -i.bckp 's/LINKFORSHARED/PY_LDFLAGS/g' ./configure
      diff configure.bckp configure
  fi

  echo " Configure LHAPDF: $CXXFLAGS for PYTHON $PYVAR"
 
  # ensure that a recent cython is available (needed since python3.13)
  for module in cython
  do
      echo "module= $module"
      if  `python -c "import $module"`; then
          echo "working"
      else
          echo "use pip to install: pip install $module  --target=$LOCAL/python$PYVAR"
          python -m pip install  $module  --target=$LOCAL/python$PYVAR --upgrade
      fi
  done

  # The python module is optional (MG5aMC only needs it for systematics) but
  # LHAPDF builds wrappers/ before bin/, so a failing python build (no Python.h,
  # e.g. python3.X-devel missing on EL9/lxplus, or no usable libpython) would
  # abort the full installation. Build the C++ library alone in that case.
  # Note: PYTHON must be emptied for --disable-python to have any effect.
  PYEXE="${PYTHON:-python}"
  WITH_PY=1
  if ! "$PYEXE" -c "import os, sys, sysconfig; sys.exit(not os.path.isfile(os.path.join(sysconfig.get_paths()['include'], 'Python.h')))"; then
      echo "WARNING: Python.h not found for $PYEXE (python development headers missing)."
      echo "WARNING: LHAPDF will be installed WITHOUT its python module."
      WITH_PY=0
  fi

  configure_lhapdf () {
      if [[ $WITH_PY == 1 ]]; then
          LIBRARY_PATH=$LD_LIBRARY_PATH ./configure CXXFLAGS="$CXXFLAGS" --prefix=$LOCAL --bindir=$LOCAL/bin --datadir=$LOCAL/share --libdir=$LOCAL/lib --enable-static
      else
          PYTHON= LIBRARY_PATH=$LD_LIBRARY_PATH ./configure CXXFLAGS="$CXXFLAGS" --prefix=$LOCAL --bindir=$LOCAL/bin --datadir=$LOCAL/share --libdir=$LOCAL/lib --enable-static --disable-python
      fi
  }

  configure_lhapdf || exit 1
  echo " Compile LHAPDF6"
  if ! LIBRARY_PATH=$LD_LIBRARY_PATH make; then
      if [[ $WITH_PY == 1 ]]; then
          echo "WARNING: LHAPDF compilation failed with the python module (see above)."
          echo "WARNING: Retrying WITHOUT the python module."
          WITH_PY=0
          configure_lhapdf || exit 1
          LIBRARY_PATH=$LD_LIBRARY_PATH make || exit 1
      else
          exit 1
      fi
  fi

  echo " Install LHAPDF6"
  LIBRARY_PATH=$LD_LIBRARY_PATH make install || exit 1
  if [[ $WITH_PY == 0 ]]; then
      echo "WARNING: LHAPDF installed without python module: systematics will not be available."
  fi

  echo "copy index and conf file"
  cd $INSTALLD
  index="$(find . -name 'pdfsets.index')"
  cp $index $INSTALLD/share/LHAPDF/
  conf="$(find . -name 'lhapdf.conf')"
  cp $conf $INSTALLD/share/LHAPDF/

#  echo " Get LHAPDF sets"
#  cd $INSTALLD/share/LHAPDF
#  wget --no-parent --recursive --level=1 -e robots=off -A.tar.gz -nd https://www.hepforge.org/archive/lhapdf/pdfsets/6.1/
#  ls -1 *.tar.gz | while read line; do tar xvfz $line; done

# Get default NNPDF for MG5aMC
  if [ -f $LOCAL/bin/lhapdf ]; then
      cd $INSTALLD/share/LHAPDF;
      weblo="http://lhapdfsets.web.cern.ch/lhapdfsets/current/NNPDF23_lo_as_0130_qed.tar.gz"
      webnlo="http://lhapdfsets.web.cern.ch/lhapdfsets/current/NNPDF23_nlo_as_0119_qed.tar.gz"
      if ! command -v wget &> /dev/null
      then
         curl -o NNPDF23_lo_as_0130_qed.tar.gz $weblo
         curl -o NNPDF23_nlo_as_0119_qed.tar.gz $webnlo
      else
         wget $weblo -O NNPDF23_lo_as_0130_qed.tar.gz
         wget $webnlo -O NNPDF23_nlo_as_0119_qed.tar.gz
      fi

      tar xfz  NNPDF23_lo_as_0130_qed.tar.gz
      tar xfz NNPDF23_nlo_as_0119_qed.tar.gz
  else
      exit 1
  fi
  echo " Finished LHAPDF6 installation"
  cd $workd
  ls $LOCAL/bin

}

set_environment "$@"
 python() {
     `which python$PYVAR` "$@"
 }
 export -f python
 pip(){
     `which pip$PYVAR` "$@"
 }
 export -f pip


run "$@"


