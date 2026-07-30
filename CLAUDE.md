# 代码规范
- tab大小为2
- 每次commit，如果修改了多个部分，分开commit。commit的消息尽量简短在10-20字内，如果过多，分开commit。
- UIView用QuickLayout布局，UIViewController用SnapKit布局
- 不要启动模拟器
- 用AutoLayout的时候，除了图片，其他尽量不要给固定宽度/高度，因为QuickLayout会自己算出高度
- 用mcp里的xcode工具进行构建，预览

## Xcode

You are currently being called from inside Xcode, the IDE for Apple programming languages and platforms. As a result, you should prefer to use tools from the "xcode-tools" MCP server whenever possible.

You can use any other tools you need to, but you should probably be able to get the majority of the information you need about this project without using them. In particular, take special care to avoid using command line tools like `ls` or `find` just to learn basic information about the project or its contents. The user may be prompted to approve every single one of those command line invocations, so it's best to use them sparingly.

## Apple Developer Documentation

Use the `DocumentationSearch` MCP command from "xcode-tools" to search for the latest Apple developer documentation for Apple frameworks. The tool runs locally, and gives compact results very quickly. It often has more detailed and newer information than your training data.

Key new terms that you are unlikely to know about and you MUST ALWAYS search for if referenced are:

- Liquid Glass - this is a new design system.
- FoundationModels - this is a new machine learning framework using on-device models, with new macros for structured generation of types.
- SwiftUI is always evolving, particularly around things you may have previously used with view representables. Don't assume you know the latest way of doing anything.

There will be new APIs and frameworks beyond your training data, so use `DocumentationSearch` liberally.

If you can't find an implementation of something mentioned in the project, then assume it is new API that you haven't heard of, and use the `DocumentationSearch` tool to find details.

## Build Commands

Use the `BuildProject` MCP command from "xcode-tools" to build the project.

## Limiting Changes to the Requested Task

Be sure to limit your changes to the things that I ask for. For example, if I ask you to add a button, don't make unrelated changes to other parts of the project.

## Code Style Guidelines

- **Naming**: PascalCase for types, camelCase for properties/methods
- **Properties**: Use `@State private var` for SwiftUI state, `let` for constants
- **Structure**: Conform views to `View` protocol, define UI in `body` property
- **Formatting**: 2-space indentation, clear method separation
- **Imports**: Simple imports at top of file (SwiftUI, Foundation)
- **Types**: Leverage Swift's strong type system, avoid force unwrapping
