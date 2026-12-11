import { Injectable, Logger } from '@firefly/core';
import { WebSocketGateway, SubscribeMessage, ConnectedSocket, MessageBody } from '@firefly/websocket';
import type { WebSocketClient, OnGatewayConnection, OnGatewayDisconnect } from '@firefly/websocket';

interface ChatMessage {
  sender: string;
  room: string;
  text: string;
  timestamp: number;
}

interface JoinResult {
  room: string;
  clientId: string;
}

@Injectable()
@WebSocketGateway('/chat')
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect {
  private clients: Map<string, WebSocketClient> = new Map();

  handleConnection(client: WebSocketClient): void {
    this.clients.set(client.id, client);
    Logger.info('Chat client connected: %{public}s', client.id);
    const welcomeData: ESObject = { message: 'Welcome to chat!' } as ESObject;
    const welcome: ESObject = { event: 'system', data: welcomeData } as ESObject;
    client.send(JSON.stringify(welcome));
  }

  handleDisconnect(client: WebSocketClient): void {
    this.clients.delete(client.id);
    Logger.info('Chat client disconnected: %{public}s', client.id);
  }

  @SubscribeMessage('send_message')
  onMessage(
    @ConnectedSocket() client: WebSocketClient,
    @MessageBody() body: ESObject
  ): void {
    const bodyObj: ESObject = body;
    const room: string = (bodyObj as Record<string, string>)['room'] || 'general';
    const text: string = (bodyObj as Record<string, string>)['text'] || '';

    const message: ChatMessage = {
      sender: client.id,
      room: room,
      text: text,
      timestamp: Date.now(),
    };

    const payload: ESObject = { event: 'new_message', data: message } as ESObject;
    this.clients.forEach((c: WebSocketClient) => {
      c.send(JSON.stringify(payload));
    });
  }

  @SubscribeMessage('join_room')
  onJoinRoom(
    @ConnectedSocket() client: WebSocketClient,
    @MessageBody('room') room?: string
  ): void {
    const result: JoinResult = { room: room || 'general', clientId: client.id };
    const payload: ESObject = { event: 'joined_room', data: result } as ESObject;
    client.send(JSON.stringify(payload));
  }
}
