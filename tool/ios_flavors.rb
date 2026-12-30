# tool/ios_flavors.rb
#
# Deja el proyecto de Xcode con una configuración por ciudad, igual que los
# flavors de Android:
#
#   ruby tool/ios_flavors.rb           aplica los cambios
#   ruby tool/ios_flavors.rb --check   no cambia nada; sale con 1 si falta algo
#
# Qué deja hecho (se puede repetir: si ya está, no toca nada):
#   - Por cada ciudad, las configuraciones Debug-<ciudad>, Profile-<ciudad> y
#     Release-<ciudad> y un esquema <ciudad>, que es lo que busca
#     `flutter build ios --flavor <ciudad>`.
#   - Identificador y nombre visible propios de cada ciudad.
#   - iOS mínimo y solo iPhone en todas las configuraciones.
#   - Un paso de compilación que impide archivar (paquete para la tienda) sin
#     clave de Google Maps.
#
# Para añadir una ciudad: una línea en FLAVORS y volver a ejecutarlo.
#
# Dependencia: la gema xcodeproj (viene con CocoaPods).
#   gem install xcodeproj -v 1.29.0
#
# Códigos de salida: 0 hecho o ya estaba · 1 error o, con --check, falta algo
# (el motivo va a stderr).

# El proyecto y este fichero son UTF-8 aunque la terminal no lo declare.
Encoding.default_external = Encoding::UTF_8

begin
  require 'xcodeproj'
rescue LoadError
  warn 'ios_flavors: falta la gema xcodeproj. Instálala con: gem install xcodeproj -v 1.29.0'
  exit 1
end

# --- Supuestos ---------------------------------------------------------------

# google_maps_flutter_ios 2.15.7 admite iOS 14, pero con 14 CocoaPods solo
# puede elegir el SDK de Google Maps 8.4 (de 2024): los 9.x piden iOS 15.
# Todo iPhone que llega a iOS 14 llega también a iOS 15.
MIN_IOS = '15.0'

# Mismo identificador base que `applicationId` en android/app/build.gradle.kts.
BASE_BUNDLE_ID = 'com.r3recymed.aparcabicis'

# Ciudad => nombre bajo el icono. Los mismos que `app_name` en Android.
FLAVORS = {
  'demo' => 'Aparcabicis Demo',
  'palma' => 'Aparcabicis Palma',
}.freeze

# Nombre de la app cuando se compila sin --flavor (esquema Runner).
DEFAULT_DISPLAY_NAME = 'Aparcabicis'

# "1" = iPhone. La app no se ofrece para iPad.
DEVICE_FAMILY = '1'

BUILD_TYPES = %w[Debug Profile Release].freeze

MAPS_PHASE_NAME = 'Comprobar la clave de Google Maps'
# Solo ASCII: este texto queda dentro del proyecto, que leen CocoaPods,
# Flutter y Xcode, cada uno con su idea de la codificación.
MAPS_PHASE_SCRIPT = <<~'SH'
  # La clave llega de ios/Flutter/Secrets.xcconfig, que no se sube al
  # repositorio. Sin ella el mapa sale en blanco: se avisa al compilar y no se
  # deja archivar (el paquete para la tienda).
  if ! printf '%s' "${MAPS_API_KEY:-}" | grep -Eq '^AIza[0-9A-Za-z_-]{35}$'; then
    if [ "${ACTION:-}" = "install" ]; then
      echo "error: falta la clave de Google Maps. Ejecuta tool/preparar_ios.sh para crear ios/Flutter/Secrets.xcconfig."
      exit 1
    fi
    echo "warning: sin clave de Google Maps en ios/Flutter/Secrets.xcconfig: el mapa sale en blanco."
  fi
SH

ROOT = File.expand_path('..', __dir__)
IOS_DIR = File.join(ROOT, 'ios')
PROJECT_PATH = File.join(IOS_DIR, 'Runner.xcodeproj')
SCHEMES_DIR = File.join(PROJECT_PATH, 'xcshareddata', 'xcschemes')
BASE_SCHEME = File.join(SCHEMES_DIR, 'Runner.xcscheme')

# -----------------------------------------------------------------------------

CHECK_ONLY = ARGV.include?('--check')
unknown = ARGV - ['--check']
unless unknown.empty?
  warn "ios_flavors: opción desconocida: #{unknown.join(' ')}. Uso: ruby tool/ios_flavors.rb [--check]"
  exit 1
end

$changes = []

def change(description)
  $changes << description
  yield unless CHECK_ONLY
end

def set_setting(config, key, value, owner)
  return if config.build_settings[key] == value

  change("#{owner} · #{config.name}: #{key} = #{value}") do
    config.build_settings[key] = value
  end
end

# Fichero .xcconfig de una configuración de ciudad. Incluye el de CocoaPods
# de ESA configuración: con el genérico (Pods-Runner.debug.xcconfig) Xcode no
# encontraría los frameworks de los plugins.
def xcconfig_content(type, flavor)
  <<~XCCONFIG
    // ios/Flutter/#{type}-#{flavor}.xcconfig
    // Generado por tool/ios_flavors.rb. No editar a mano.
    #include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.#{type.downcase}-#{flavor}.xcconfig"
    #include "Generated.xcconfig"
    #include? "Secrets.xcconfig"
  XCCONFIG
end

def write_if_different(path, content, description)
  return if File.exist?(path) && File.read(path) == content

  change(description) { File.write(path, content) }
end

def flutter_group(project)
  group = project.main_group.children.find { |child| child.display_name == 'Flutter' }
  raise 'el proyecto no tiene el grupo Flutter' if group.nil?

  group
end

def file_reference(project, name)
  group = flutter_group(project)
  existing = group.files.find { |file| file.path == name }
  return existing unless existing.nil?

  reference = nil
  change("referencia a Flutter/#{name} en el proyecto") { reference = group.new_file(name) }
  reference
end

# Configuración de ciudad, copiada de la genérica del mismo tipo si no existe.
def flavor_config(project, list, owner, type, flavor)
  name = "#{type}-#{flavor}"
  existing = list.build_configurations.find { |config| config.name == name }
  return existing unless existing.nil?

  base = list.build_configurations.find { |config| config.name == type }
  raise "#{owner} no tiene la configuración #{type}" if base.nil?

  created = nil
  change("#{owner}: nueva configuración #{name}") do
    created = project.new(Xcodeproj::Project::Object::XCBuildConfiguration)
    created.name = name
    created.build_settings = Marshal.load(Marshal.dump(base.build_settings))
    created.base_configuration_reference = base.base_configuration_reference
    list.build_configurations << created
  end
  created
end

def scheme_for(flavor)
  content = File.read(BASE_SCHEME)
  BUILD_TYPES.each do |type|
    content = content.gsub(%(buildConfiguration = "#{type}"), %(buildConfiguration = "#{type}-#{flavor}"))
  end
  content
end

begin
  raise "no existe #{PROJECT_PATH}" unless File.directory?(PROJECT_PATH)
  raise "no existe #{BASE_SCHEME}" unless File.file?(BASE_SCHEME)

  project = Xcodeproj::Project.open(PROJECT_PATH)
  runner = project.targets.find { |target| target.name == 'Runner' }
  tests = project.targets.find { |target| target.name == 'RunnerTests' }
  raise 'el proyecto no tiene el target Runner' if runner.nil?

  FLAVORS.each do |flavor, display_name|
    BUILD_TYPES.each do |type|
      flavor_config(project, project.build_configuration_list, 'Proyecto', type, flavor)

      xcconfig = "#{type}-#{flavor}.xcconfig"
      write_if_different(
        File.join(IOS_DIR, 'Flutter', xcconfig),
        xcconfig_content(type, flavor),
        "fichero ios/Flutter/#{xcconfig}"
      )
      reference = file_reference(project, xcconfig)

      config = flavor_config(project, runner.build_configuration_list, 'Runner', type, flavor)
      unless config.nil?
        set_setting(config, 'PRODUCT_BUNDLE_IDENTIFIER', "#{BASE_BUNDLE_ID}.#{flavor}", 'Runner')
        set_setting(config, 'APP_DISPLAY_NAME', display_name, 'Runner')
        if !reference.nil? && config.base_configuration_reference != reference
          change("Runner · #{config.name}: usa Flutter/#{xcconfig}") do
            config.base_configuration_reference = reference
          end
        end
      end

      next if tests.nil?

      test_config = flavor_config(project, tests.build_configuration_list, 'RunnerTests', type, flavor)
      next if test_config.nil?

      set_setting(test_config, 'PRODUCT_BUNDLE_IDENTIFIER', "#{BASE_BUNDLE_ID}.#{flavor}.RunnerTests", 'RunnerTests')
      # CocoaPods pone aquí su propio xcconfig de esta configuración al instalar.
      generic = tests.build_configurations.find { |candidate| candidate.name == type }
      if !generic.nil? && !test_config.base_configuration_reference.nil? &&
         test_config.base_configuration_reference == generic.base_configuration_reference
        change("RunnerTests · #{test_config.name}: sin xcconfig heredado") do
          test_config.base_configuration_reference = nil
        end
      end
    end

    write_if_different(
      File.join(SCHEMES_DIR, "#{flavor}.xcscheme"),
      scheme_for(flavor),
      "esquema #{flavor}"
    )
  end

  runner.build_configurations.each do |config|
    set_setting(config, 'TARGETED_DEVICE_FAMILY', DEVICE_FAMILY, 'Runner')
    next if FLAVORS.keys.any? { |flavor| config.name.end_with?("-#{flavor}") }

    set_setting(config, 'APP_DISPLAY_NAME', DEFAULT_DISPLAY_NAME, 'Runner')
  end

  (project.build_configurations + project.targets.flat_map(&:build_configurations)).each do |config|
    next unless config.build_settings.key?('IPHONEOS_DEPLOYMENT_TARGET')

    set_setting(config, 'IPHONEOS_DEPLOYMENT_TARGET', MIN_IOS, 'Proyecto y targets')
  end
  project.build_configurations.each do |config|
    next unless config.build_settings.key?('TARGETED_DEVICE_FAMILY')

    set_setting(config, 'TARGETED_DEVICE_FAMILY', DEVICE_FAMILY, 'Proyecto')
  end

  phase = runner.shell_script_build_phases.find { |candidate| candidate.name == MAPS_PHASE_NAME }
  if phase.nil?
    change("Runner: paso «#{MAPS_PHASE_NAME}»") do
      phase = runner.new_shell_script_build_phase(MAPS_PHASE_NAME)
      phase.shell_script = MAPS_PHASE_SCRIPT
      phase.always_out_of_date = '1'
      runner.build_phases.move(phase, 0)
    end
  elsif phase.shell_script != MAPS_PHASE_SCRIPT
    change("Runner: paso «#{MAPS_PHASE_NAME}» actualizado") { phase.shell_script = MAPS_PHASE_SCRIPT }
  end

  if $changes.empty?
    puts 'El proyecto de Xcode ya tiene la configuración por ciudad: nada que hacer.'
    exit 0
  end

  if CHECK_ONLY
    warn "ios_flavors: al proyecto de Xcode le falta (ejecuta ruby tool/ios_flavors.rb):"
    $changes.each { |description| warn "  - #{description}" }
    exit 1
  end

  project.save
  $changes.each { |description| puts "Hecho: #{description}" }
  puts "Ciudades configuradas: #{FLAVORS.keys.join(', ')}. iOS mínimo #{MIN_IOS}, solo iPhone."
rescue StandardError => e
  warn "ios_flavors: #{e.message}"
  exit 1
end
