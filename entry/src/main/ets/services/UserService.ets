import { Injectable } from '@firefly/core';

export interface User {
  id: number;
  name: string;
  email?: string;
}

export interface UserInput {
  name: string;
  email?: string;
}

@Injectable()
export class UserService {
  private users: Array<User> = [
    { id: 1, name: 'Alice', email: 'alice@example.com' },
    { id: 2, name: 'Bob', email: 'bob@example.com' },
  ];
  private nextId: number = 3;

  findAll(): Array<User> {
    return this.users;
  }

  findOne(id: number): User | undefined {
    for (let i = 0; i < this.users.length; i++) {
      if (this.users[i].id === id) {
        return this.users[i];
      }
    }
    return undefined;
  }

  create(user: UserInput): User {
    const newUser: User = {
      id: this.nextId++,
      name: user.name,
      email: user.email,
    };
    this.users.push(newUser);
    return newUser;
  }

  update(id: number, user: UserInput): User | undefined {
    for (let i = 0; i < this.users.length; i++) {
      if (this.users[i].id === id) {
        this.users[i] = {
          id: id,
          name: user.name !== undefined ? user.name : this.users[i].name,
          email: user.email !== undefined ? user.email : this.users[i].email,
        };
        return this.users[i];
      }
    }
    return undefined;
  }

  remove(id: number): boolean {
    for (let i = 0; i < this.users.length; i++) {
      if (this.users[i].id === id) {
        this.users.splice(i, 1);
        return true;
      }
    }
    return false;
  }
}
