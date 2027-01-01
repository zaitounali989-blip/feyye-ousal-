# Byethayya2 l project taba3 l iPhone ba3d "flutter create --platforms=ios". Byemshe 3a macOS.
require 'xcodeproj'
require 'fileutils'
require 'json'

RES = __dir__
APP = 'ios/Runner'
ID = 'com.feyyeousal.feyyeOusal'
MIN_IOS = '15.0'

# ---- Info.plist ----
info = Xcodeproj::Plist.read_from_path("#{APP}/Info.plist")
info.merge!(
  'CFBundleDisplayName' => 'فيي أوصل؟',
  'CFBundleName' => 'Feyye Ousal',
  'CFBundleDevelopmentRegion' => 'ar',
  'CFBundleLocalizations' => %w[ar en fr],
  'NSLocationWhenInUseUsageDescription' => 'لنفتح الخريطة عند مكانك ونحسب الطريق من عندك.',
  # L plugin fi l code taba3 "always", fa Apple bado l jemle. L app ma byotlob illa "while using".
  'NSLocationAlwaysAndWhenInUseUsageDescription' => 'لنفتح الخريطة عند مكانك ونحسب الطريق من عندك، أثناء استعمال التطبيق فقط.',
  # HTTPS l 3adiye bas.
  'ITSAppUsesNonExemptEncryption' => false,
  'UISupportedInterfaceOrientations' => ['UIInterfaceOrientationPortrait']
)
info.delete('UISupportedInterfaceOrientations~ipad')
Xcodeproj::Plist.write_to_path(info, "#{APP}/Info.plist")

LOCATION = {
  'ar' => info['NSLocationWhenInUseUsageDescription'],
  'en' => 'To open the map where you are and work out the route from your place.',
  'fr' => "Pour ouvrir la carte là où vous êtes et calculer l'itinéraire depuis votre position."
}.freeze
LOCATION.each do |lang, text|
  FileUtils.mkdir_p("#{APP}/#{lang}.lproj")
  File.write("#{APP}/#{lang}.lproj/InfoPlist.strings", <<~S)
    "CFBundleDisplayName" = "#{lang == 'ar' ? 'فيي أوصل؟' : 'Feyye Ousal?'}";
    "NSLocationWhenInUseUsageDescription" = "#{text}";
    "NSLocationAlwaysAndWhenInUseUsageDescription" = "#{text}";
  S
end

# ---- Icon w awwal shashe ----
def asset(name, json, files = {})
  dir = "#{APP}/Assets.xcassets/#{name}"
  FileUtils.rm_rf(dir)
  FileUtils.mkdir_p(dir)
  files.each { |to, from| FileUtils.cp("#{RES}/#{from}", "#{dir}/#{to}") }
  File.write("#{dir}/Contents.json", JSON.pretty_generate(json.merge('info' => { 'author' => 'xcode', 'version' => 1 })))
end
DARK = { 'appearances' => [{ 'appearance' => 'luminosity', 'value' => 'dark' }] }.freeze
asset('AppIcon.appiconset',
      { 'images' => [{ 'filename' => 'icon.png', 'idiom' => 'universal', 'platform' => 'ios', 'size' => '1024x1024' }] },
      { 'icon.png' => 'icon.png' })
images = (1..3).flat_map do |n|
  [{ 'idiom' => 'universal', 'scale' => "#{n}x", 'filename' => "launch@#{n}x.png" },
   { 'idiom' => 'universal', 'scale' => "#{n}x", 'filename' => "launch-dark@#{n}x.png" }.merge(DARK)]
end
asset('LaunchImage.imageset', { 'images' => images }, images.to_h { |i| [i['filename'], i['filename']] })
def rgb(hex)
  r, g, b = hex.scan(/../).map { |c| "0x#{c}" }
  { 'color-space' => 'srgb', 'components' => { 'red' => r, 'green' => g, 'blue' => b, 'alpha' => '1.000' } }
end
asset('LaunchBackground.colorset',
      { 'colors' => [{ 'idiom' => 'universal', 'color' => rgb('F1F3F1') },
                     { 'idiom' => 'universal', 'color' => rgb('151C23') }.merge(DARK)] })
FileUtils.cp("#{RES}/LaunchScreen.storyboard", "#{APP}/Base.lproj/LaunchScreen.storyboard")
FileUtils.cp("#{RES}/PrivacyInfo.xcprivacy", "#{APP}/PrivacyInfo.xcprivacy")

# ---- Google Maps ----
delegate = "#{APP}/AppDelegate.swift"
swift = File.read(delegate)
launch = '    return super.application(application, didFinishLaunchingWithOptions'
abort('AppDelegate.swift tghayyar') unless swift.include?(launch)
swift.sub!('import UIKit', "import GoogleMaps\nimport UIKit")
swift.sub!(launch) { "    GMSServices.provideAPIKey(\"#{ENV.fetch('MAPS_KEY', '')}\")\n#{launch}" }
File.write(delegate, swift)

# ---- Xcode project ----
project = Xcodeproj::Project.open('ios/Runner.xcodeproj')
runner = project.targets.find { |t| t.name == 'Runner' }
group = project.main_group['Runner']
runner.add_resources([group.new_reference('PrivacyInfo.xcprivacy')])
strings = group.new_variant_group('InfoPlist.strings')
LOCATION.each_key { |l| strings.new_reference("#{l}.lproj/InfoPlist.strings").name = l }
runner.add_resources([strings])
project.root_object.known_regions = %w[en Base ar fr]
project.build_configurations.each { |c| c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = MIN_IOS }
runner.build_configurations.each do |c|
  c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = ID
  c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = MIN_IOS
  c.build_settings['TARGETED_DEVICE_FAMILY'] = '1'
end
project.save

if File.exist?('ios/Podfile')
  pods = File.read('ios/Podfile')
  File.write('ios/Podfile', pods.sub(/^#?\s*platform :ios.*$/, "platform :ios, '#{MIN_IOS}'"))
end
puts "iPhone project ready: #{ID}, iOS #{MIN_IOS}+"
