# Uncomment the next line to define a global platform for your project
platform :ios, '16.6'
inhibit_all_warnings!

target 'Pathy' do
  # Comment the next line if you don't want to use dynamic frameworks
  use_frameworks!

  # 地图库
	pod 'MapboxMaps', '11.25.0'
  
  # 第三方统计
  pod 'AppsFlyerFramework', '~> 6.17'
  pod 'PurchaseConnector', '~> 6.17'
  pod 'ThinkingSDK'

  # UI 调试库
  pod 'LookinServer', :subspecs => ['Swift'], :configurations => ['Debug']
	
	pod 'SnapKit'
	pod 'AWSS3'
	pod 'Defaults'
	
	pod 'Kingfisher'
	
	pod 'Pageboy'
	
	pod 'Then'
	
	pod 'DGCharts'

	pod 'MJRefresh'

	pod 'WCDB.swift', '~> 2.1'

	post_install do |installer|
			installer.pods_project.targets.each do |target|
				target.build_configurations.each do |config|
					config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
				end
			end
	end
end
