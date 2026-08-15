import * as vscode from 'vscode';
import {
  LanguageClient,
  LanguageClientOptions,
  ServerOptions,
} from 'vscode-languageclient/node';
import { spawn, ChildProcess } from 'child_process';
import * as path from 'path';
import * as fs from 'fs';

let client: LanguageClient;

export function activate(context: vscode.ExtensionContext) {
  // Server options — run the LSP server
  const serverModule = context.asAbsolutePath(
    path.join('out', 'lsp-server.js')
  );

  const serverOptions: ServerOptions = {
    run: {
      module: serverModule,
      transport: { kind: 0 /* stdio */ },
    },
    debug: {
      module: serverModule,
      transport: { kind: 0 /* stdio */ },
    },
  };

  // Client options
  const clientOptions: LanguageClientOptions = {
    documentSelector: [{ scheme: 'file', language: 'valoric' }],
    synchronize: {
      fileEvents: vscode.workspace.createFileSystemWatcher('**/*.{val,vrc,valoric}'),
    },
    outputChannelName: 'Valoric LSP',
    traceOutputChannel: vscode.window.createOutputChannel('Valoric LSP Trace'),
  };

  client = new LanguageClient(
    'valoric',
    'Valoric Language Server',
    serverOptions,
    clientOptions
  );

  // Register commands
  context.subscriptions.push(
    vscode.commands.registerCommand('valoric.runFile', runValoricFile)
  );
  context.subscriptions.push(
    vscode.commands.registerCommand('valoric.optimize', showOptimizedBytecode)
  );
  context.subscriptions.push(
    vscode.commands.registerCommand('valoric.repl', startRepl)
  );

  // Status bar item
  const statusBar = vscode.window.createStatusBarItem(
    vscode.StatusBarAlignment.Left
  );
  statusBar.text = '$(chip) Valoric';
  statusBar.tooltip = 'Valoric Lisp — RISC Bytecode VM';
  statusBar.command = 'valoric.runFile';
  statusBar.show();
  context.subscriptions.push(statusBar);

  client.start();
}

async function runValoricFile() {
  const editor = vscode.window.activeTextEditor;
  if (!editor) {
    vscode.window.showWarningMessage('No active editor');
    return;
  }

  if (editor.document.languageId !== 'valoric') {
    vscode.window.showWarningMessage('Active file is not a Valoric file');
    return;
  }

  const config = vscode.workspace.getConfiguration('valoric');
  const executable = config.get<string>('executablePath', 'valoric');
  const filePath = editor.document.uri.fsPath;

  // Save first
  await editor.document.save();

  const terminal = vscode.window.createTerminal('Valoric');
  terminal.show();
  terminal.sendText(`${executable} --file "${filePath}"`);
}

async function showOptimizedBytecode() {
  const editor = vscode.window.activeTextEditor;
  if (!editor || editor.document.languageId !== 'valoric') {
    return;
  }

  const config = vscode.workspace.getConfiguration('valoric');
  const executable = config.get<string>('executablePath', 'valoric');
  const filePath = editor.document.uri.fsPath;
  await editor.document.save();

  const terminal = vscode.window.createTerminal('Valoric Optimizer');
  terminal.show();
  terminal.sendText(`${executable} --trace --file "${filePath}"`);
}

async function startRepl() {
  const config = vscode.workspace.getConfiguration('valoric');
  const executable = config.get<string>('executablePath', 'valoric');
  const terminal = vscode.window.createTerminal('Valoric REPL');
  terminal.show();
  terminal.sendText(`${executable} --repl`);
}

export function deactivate(): Thenable<void> | undefined {
  if (!client) {
    return undefined;
  }
  return client.stop();
}
