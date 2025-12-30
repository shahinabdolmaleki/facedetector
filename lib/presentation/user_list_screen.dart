import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../logic/bloc/face_bloc.dart';
import '../logic/bloc/face_event.dart';
import '../logic/bloc/face_state.dart';

class UserListScreen extends StatelessWidget {
  const UserListScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Registered Users"),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_forever),
            tooltip: "Delete All",
            onPressed: () {
               showDialog(context: context, builder: (ctx) => AlertDialog(
                 title: const Text("Delete All"),
                 content: const Text("Are you sure you want to delete all users?"),
                 actions: [
                   TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("No")),
                   TextButton(onPressed: () {
                     context.read<FaceBloc>().add(DeleteAllFaces());
                     Navigator.pop(ctx);
                   }, child: const Text("Yes", style: TextStyle(color: Colors.red))),
                 ],
               ));
            },
          )
        ],
      ),
      body: BlocBuilder<FaceBloc, FaceState>(
        builder: (context, state) {
          if (state is FaceReady) {
            final users = state.registeredUsers;
            if (users.isEmpty) return const Center(child: Text("No users found"));

            return ListView.builder(
              itemCount: users.length,
              itemBuilder: (context, index) {
                final user = users[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundImage: user.imagePath.isNotEmpty ? FileImage(File(user.imagePath)) : null,
                      child: user.imagePath.isEmpty ? const Icon(Icons.person) : null,
                    ),
                    title: Text(user.name),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => context.read<FaceBloc>().add(DeleteUser(user)),
                    ),
                  ),
                );
              },
            );
          }
          return const Center(child: CircularProgressIndicator());
        },
      ),
    );
  }
}