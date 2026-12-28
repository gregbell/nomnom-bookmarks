# Throwaway until milestone 5. Adds a share extension target to the Flutter
# iPhone project without opening Xcode.
#   ruby add_share_extension.rb <repo root>
require 'xcodeproj'

ROOT = File.expand_path(ARGV.fetch(0))
NAME = 'ShareExtension'
project = Xcodeproj::Project.open("#{ROOT}/ios/Runner.xcodeproj")
runner = project.targets.find { |t| t.name == 'Runner' }
abort "#{NAME} is already there" if project.targets.any? { |t| t.name == NAME }

app_id = runner.build_configurations.first.build_settings['PRODUCT_BUNDLE_IDENTIFIER']
minimum = project.build_configurations.first.build_settings['IPHONEOS_DEPLOYMENT_TARGET']
ext = project.new_target(:app_extension, NAME, :ios, minimum, nil, :swift)

group = project.main_group.new_group(NAME, NAME)
ext.source_build_phase.add_file_reference(group.new_file('ShareViewController.swift'))
group.new_file('Info.plist')
group.new_file("#{NAME}.entitlements")

ext.build_configurations.each do |config|
  # The app's own settings carry Flutter's version numbers. Apple requires the
  # extension's version to match the app's.
  config.base_configuration_reference = runner.build_configurations
    .find { |c| c.name == config.name }.base_configuration_reference
  config.build_settings.merge!(
    'PRODUCT_NAME' => NAME,
    'PRODUCT_BUNDLE_IDENTIFIER' => "#{app_id}.#{NAME}",
    'INFOPLIST_FILE' => "#{NAME}/Info.plist",
    'CODE_SIGN_ENTITLEMENTS' => "#{NAME}/#{NAME}.entitlements",
    'SWIFT_VERSION' => '5.0',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'SKIP_INSTALL' => 'YES',
  )
end

runner.add_dependency(ext)
embed = runner.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embed.add_file_reference(ext.product_reference).settings =
  { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Flutter's "Thin Binary" step reads the finished app. Embedding after it makes
# Xcode report a dependency cycle, so embed first.
thin = runner.build_phases.find { |p| p.display_name == 'Thin Binary' } or abort 'no Thin Binary step'
runner.build_phases.move(embed, runner.build_phases.index(thin))

# The app reads the same shared inbox.
runner.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = "#{NAME}/#{NAME}.entitlements"
end

project.save
puts runner.build_phases.map(&:display_name).join(' > ')
